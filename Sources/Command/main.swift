import Foundation
import Darwin

// The Terminal client owns the write end of a pipe. Only its short-lived worker
// changes system settings. Closing Terminal or losing the client closes the pipe.
#if SESSION_TEST
let marker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
#else
let marker = "/var/db/com.drakedon.StayUp.Terminal.restore"
#endif

func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(1)
}

func settings(_ arguments: [String]) -> Settings {
    var args = arguments
    let external = args.contains("--ac-only")
    args.removeAll { $0 == "--ac-only" }
    let minutes = Int(args.first ?? "60") ?? -1
    let rules = Settings(durationMinutes: minutes, powerRequired: external)
    guard args.count <= 1, rules.valid else {
        fail("Use one of these durations in minutes: 15, 30, 45, 60, 90, 120, 180, 240 or 0 (until stopped).")
    }
    return rules
}

func describe(_ report: Report) -> String {
    switch report.paused {
    case .unplugged: return "Paused • connect external power"
    case .lowBattery: return "Paused • battery at or below 20%"
    case .heat: return "Paused • cooling down"
    case .unknownPower: return "Paused • waiting for power data"
    case nil: return "Staying awake"
    }
}

func worker(_ options: Settings) {
    #if SESSION_TEST
    guard geteuid() != 0 else { fail("Test must be unprivileged") }
    defer { try? FileManager.default.removeItem(atPath: marker + ".lock") }
    #else
    guard geteuid() == 0, isatty(STDIN_FILENO) == 0 else { fail("Start StayUp normally from Terminal.") }
    #endif
    // A second invocation must never clean up the first session's marker.
    let lock = open(marker + ".lock", O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { fail("Another Terminal session is active.") }
    defer { close(lock) }
    #if SESSION_TEST
    var awake = false
    let controller = PowerControl(marker: URL(fileURLWithPath: marker)) { args in
        if args == ["-g"] { return "SleepDisabled \(awake ? 1 : 0)" }
        awake = args.last == "1"
        print("Test power state: \(awake)")
        return ""
    }
    func sample() -> Conditions { Conditions(pluggedIn: true, percent: 85, heat: .normal) }
    #else
    let controller = PowerControl(recoveryFile: marker)
    func sample() -> Conditions { .read() }
    #endif
    let service = Coordinator(control: controller)
    let id = UUID()
    let start = Request(command: .start, settings: options)
    let refresh = Request(command: .refresh, settings: options)
    let epoch = ContinuousClock.now
    func now() -> Double {
        let d = epoch.duration(to: .now).components
        return Double(d.seconds) + Double(d.attoseconds)/1e18
    }
    // Arm cleanup before allowing the first power change. Never write a status
    // line to a closed terminal at the expense of restoring sleep.
    signal(SIGPIPE, SIG_IGN)
    let stop = DispatchSemaphore(value: 0)
    let signals = [SIGHUP, SIGINT, SIGTERM].map { number -> DispatchSourceSignal in
        signal(number, SIG_IGN)
        let listener = DispatchSource.makeSignalSource(signal: number, queue: .global())
        listener.setEventHandler { stop.signal() }
        listener.resume()
        return listener
    }
    defer { signals.forEach { $0.cancel() } }
    var report = Report()
    var started = false
    var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
    var previous = ""
    var byte: UInt8 = 0
    while stop.wait(timeout: .now()) == .timedOut {
        let ready = poll(&input, 1, 1000)
        if ready < 0 { if errno == EINTR { continue }; break }
        if ready > 0 {
            if input.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { break }
            guard read(STDIN_FILENO, &byte, 1) == 1, byte == 1 else { break }
            report = service.handle(started ? refresh : start, from: id, now: now(), sample: sample())
            started = true
        } else if started {
            report = service.tick(now: now(), sample: sample())
        } else if now() > 15 { break }
        guard started else { continue }
        if !report.running { break }
        let text = describe(report) + (report.remaining.map { String(format: " • %d:%02d left", $0/60, $0%60) } ?? "")
        if text != previous {
            print("\r" + text.padding(toLength: 65, withPad: " ", startingAt: 0), terminator: "")
            fflush(stdout)
            previous = text
        }
    }
    print("")
    service.disconnect(id)
    for _ in 0..<3 {
        if !FileManager.default.fileExists(atPath: marker) { break }
        sleep(1)
        try? controller.apply(awake: false)
    }
    if FileManager.default.fileExists(atPath: marker) {
        fail("Unable to restore sleep. Check pmset -g and run sudo pmset -a disablesleep 0.")
    }
    if let problem = report.problem { fail(problem) }
    if started { print("StayUp ended. Normal sleep is available.") }
}

func client(_ options: Settings) throws {
    guard geteuid() != 0, isatty(STDIN_FILENO) == 1,
          let executable = Bundle.main.executableURL else {
        fail("Open StayUp in Terminal as your regular Mac user.")
    }
    let duration = options.durationMinutes == 0 ? "until stopped" : "for \(options.durationMinutes) minutes"
    print("""
    StayUp  •  Keep this Mac awake \(duration)
    Keep Terminal open. Press Control-C to stop.
    Pauses when hot or at 20% battery. Keep the Mac ventilated and out of bags.
    macOS will ask for administrator permission for this session.
    """)
    if options.powerRequired { print("External power required.") }
    let pipe = Pipe()
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
    task.arguments = ["-k", "--", executable.path, "--session", String(options.durationMinutes)]
        + (options.powerRequired ? ["--ac-only"] : [])
    task.standardInput = pipe
    // sudo reads the password itself from /dev/tty. No credentials cross the pipe.
    signal(SIGPIPE, SIG_IGN)
    let end = DispatchSemaphore(value: 0)
    task.terminationHandler = { _ in end.signal() }
    try task.run()
    repeat {
        do { try pipe.fileHandleForWriting.write(contentsOf: Data([1])) }
        catch { break }
    } while end.wait(timeout: .now() + 10) == .timedOut
    try? pipe.fileHandleForWriting.close()
    task.waitUntilExit()
    if task.terminationStatus != 0 { exit(1) }
}

var arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "--session":
    worker(settings(Array(arguments.dropFirst())))
case "--help", "-h":
    print("StayUp.command [minutes] [--ac-only]\nDefault: 60 minutes. Use 0 to run until Control-C.")
case "--check":
    let sample = Conditions.read()
    print("StayUp • read-only check • \(sample.heat) • \(sample.percent.map { "\($0)%" } ?? "no battery")")
default:
    if arguments.isEmpty {
        print("StayUp  •  Minutes awake [60]  (15, 30, 45, 60, 90, 120, 180, 240 or 0 for unlimited): ", terminator: "")
        fflush(stdout)
        guard let line = readLine() else { exit(0) }
        if !line.isEmpty { arguments = [line] }
    }
    do { try client(settings(arguments)) } catch { fail(error.localizedDescription) }
}
