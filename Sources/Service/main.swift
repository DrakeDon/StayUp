import Foundation
import SystemConfiguration

// All state transitions and system writes are serialized on the main dispatch queue.
let power = PowerControl()
let coordinator = Coordinator(control: power)

final class Client: NSObject, Channel {
    let id = UUID()
    let uid: uid_t
    var closed = false
    init(uid: uid_t) { self.uid = uid }

    func close() {
        DispatchQueue.main.async {
            self.closed = true
            coordinator.disconnect(self.id)
        }
    }

    func send(_ data: Data, withReply reply: @escaping (Data) -> Void) {
        DispatchQueue.main.async {
            guard !self.closed, data.count <= 2048,
                  let request = try? JSONDecoder().decode(Request.self, from: data)
            else { reply(Data()); return }
            var console: uid_t = 0
            let result: Report
            if request.command == .start &&
                (SCDynamicStoreCopyConsoleUser(nil, &console, nil) == nil || console != self.uid) {
                result = Report(problem: "Start StayUp from the active Mac desktop.")
            } else {
                result = coordinator.handle(request, from: self.id, now: Bridge.now, sample: .read())
            }
            reply((try? JSONEncoder().encode(result)) ?? Data())
        }
    }
}

final class Listener: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let client = Client(uid: connection.effectiveUserIdentifier)
        connection.exportedInterface = NSXPCInterface(with: Channel.self)
        connection.exportedObject = client
        connection.invalidationHandler = { client.close() }
        connection.interruptionHandler = { client.close() }
        connection.resume()
        return true
    }
}

guard geteuid() == 0, Bridge.configured else { exit(1) }
let delegate = Listener()
let listener = NSXPCListener(machServiceName: Bridge.service)
listener.setConnectionCodeSigningRequirement(Bridge.requirement(for: Bridge.app))
listener.delegate = delegate
let timer = DispatchSource.makeTimerSource(queue: .main)
timer.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(100))
timer.setEventHandler { coordinator.tick(now: Bridge.now, sample: .read()) }
timer.resume()
signal(SIGTERM, SIG_IGN)
let shutdown = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
shutdown.setEventHandler {
    do { try power.apply(awake: false); exit(0) } catch { exit(1) }
}
shutdown.resume()
listener.resume()
dispatchMain()
