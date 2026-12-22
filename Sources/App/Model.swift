import AppKit
import ServiceManagement
#if !INSTALLER_BUILD
import Sparkle
#endif
import SwiftUI

@MainActor
final class Model: ObservableObject {
    @Published private(set) var status = SMAppService.Status.notRegistered
    @Published private(set) var login = false
    @Published private(set) var sample = Conditions.read()
    @Published private(set) var report = Report()
    @Published private(set) var remaining: Int?
    @Published private(set) var sending = false
    @Published private(set) var registering = false
    @Published var message: String?
    @Published var options: Settings {
        didSet {
            guard !rendering else { return }
            if let data = try? JSONEncoder().encode(options) {
                UserDefaults.standard.set(data, forKey: "rules")
            }
            if report.running { send(.configure) }
        }
    }

    private let service = SMAppService.daemon(plistName: Bridge.service + ".plist")
    private var connection: NSXPCConnection?
    private var activity: NSObjectProtocol?
    private var timer: Timer?
    private var rendering = false
    private var nextContact: TimeInterval = 0
    private var nextPoll: TimeInterval = 0
    private var end: TimeInterval?
    private var requestID: UUID?
    #if !INSTALLER_BUILD
    let updater: SPUStandardUpdaterController?
    #endif
    var installed: Bool { status == .enabled }
    var liveBuild: Bool { Bridge.configured || rendering }
    var panelOpen = false

    init() {
        if let data = UserDefaults.standard.data(forKey: "rules"),
           let rules = try? JSONDecoder().decode(Settings.self, from: data), rules.valid {
            options = rules
        } else { options = Settings() }
        #if !INSTALLER_BUILD
        if Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        } else { updater = nil }
        #endif

        poll()
        let clock = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        clock.tolerance = 0.15
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }

    func poll() {
        guard !rendering else { return }
        if Bridge.packaged {
            status = Bridge.configured && FileManager.default.isExecutableFile(
                atPath: "/Library/PrivilegedHelperTools/" + Bridge.service) ? .enabled : .notRegistered
        } else {
            status = liveBuild ? service.status : .notRegistered
        }
        login = SMAppService.mainApp.status == .enabled
        sample = .read()
        if !installed && connection != nil {
            reset("The helper is unavailable. Check Login Items in System Settings.")
        }
    }

    private func tick() {
        guard !rendering else { return }
        let now = Bridge.now
        if now >= nextPoll {
            poll()
            nextPoll = now + (panelOpen ? 2 : 12)
        }
        guard report.running else { return }
        remaining = end.map { max(0, Int(ceil($0 - now))) }
        if now >= nextContact && !sending { send(.refresh) }
    }

    func setLogin(_ enable: Bool) {
        Task {
            do {
                if enable { try SMAppService.mainApp.register() }
                else { try await SMAppService.mainApp.unregister() }
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } catch { message = error.localizedDescription }
            poll()
        }
    }

    func register() {
        guard !Bridge.packaged, liveBuild, !registering else { return }
        message = nil
        do {
            if status != .requiresApproval { try service.register() }
            poll()
            if !installed { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            poll()
            message = error.localizedDescription
        }
    }

    func removeHelper() {
        guard !Bridge.packaged, !report.running, !sending, !registering else { return }
        registering = true
        Task {
            do {
                try await service.unregister()
                reset(nil)
            } catch { message = error.localizedDescription }
            registering = false
            poll()
        }
    }

    private func reset(_ reason: String?) {
        let previous = connection
        connection = nil
        previous?.invalidate()
        requestID = nil
        sending = false
        update(Report(problem: reason))
    }

    private func update(_ value: Report) {
        report = value
        message = value.problem
        end = value.remaining.map { Bridge.now + Double($0) }
        remaining = value.remaining
        if value.running && activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "StayUp safety checks")
        } else if !value.running, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        nextContact = min(end ?? .infinity, Bridge.now + (panelOpen ? 2 : 15))
    }

    private func link() -> NSXPCConnection {
        if let connection { return connection }
        let pipe = NSXPCConnection(machServiceName: Bridge.service, options: .privileged)
        pipe.setCodeSigningRequirement(Bridge.requirement(for: Bridge.service))
        pipe.remoteObjectInterface = NSXPCInterface(with: Channel.self)
        let lost: () -> Void = { [weak self, weak pipe] in
            DispatchQueue.main.async {
                guard let self, let pipe, self.connection === pipe else { return }
                self.reset("Connection lost. The helper will end the session.")
            }
        }
        pipe.invalidationHandler = lost
        pipe.interruptionHandler = lost
        connection = pipe
        pipe.resume()
        return pipe
    }

    func send(_ command: Command) {
        guard installed, !sending, !registering,
              let payload = try? JSONEncoder().encode(Request(command: command, settings: options))
        else { return }
        let token = UUID()
        requestID = token
        sending = true
        let finish: (Data?) -> Void = { [weak self] data in
            DispatchQueue.main.async {
                guard let self, self.requestID == token else { return }
                guard let data, let value = try? JSONDecoder().decode(Report.self, from: data) else {
                    self.reset("No reply from the helper. Check its approval and code signature.")
                    return
                }
                self.requestID = nil
                self.sending = false
                self.update(value)
            }
        }
        let proxy = link().remoteObjectProxyWithErrorHandler { _ in finish(nil) } as? Channel
        proxy?.send(payload) { finish($0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 18) { finish(nil) }
    }

    func quit() {
        connection?.invalidate()
        NSApp.terminate(nil)
    }

    #if PREVIEW_BUILD
    func preview(_ state: String) {
        rendering = true
        status = .enabled
        sample = Conditions(pluggedIn: true, percent: 87, heat: .normal)
        options = Settings(durationMinutes: 60)
        switch state {
        case "setup":
            status = .notRegistered
            update(Report())
        case "paused":
            sample = Conditions(pluggedIn: false, percent: 18, heat: .warm)
            update(Report(running: true, paused: .lowBattery, remaining: 811))
        default:
            update(Report(running: true, remaining: 2836))
        }
    }
    #endif
}
