import Foundation
import Security

@main
struct ServiceChecks {
    static func main() throws {
        for identifier in [Bridge.app, Bridge.service] {
            var requirement: SecRequirement?
            let result = SecRequirementCreateWithString(Bridge.requirement(for: identifier) as CFString,
                                                        [], &requirement)
            precondition(result == errSecSuccess && requirement != nil, "Invalid XPC peer requirement")
        }
        _ = NSXPCInterface(with: Channel.self)
        _ = Conditions.read()
        let now = Bridge.now
        precondition(Bridge.now >= now)
        let text = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
        _ = try PowerFlag.parse(text)
        print("Validated both code requirements, the XPC interface, power readings and pmset output.")
    }
}
