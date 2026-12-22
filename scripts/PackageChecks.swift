import Foundation
import Security

@main
struct PackageChecks {
    static func main() throws {
        let base = CommandLine.arguments[1]
        let pins = try String(contentsOfFile: base + Bridge.manifest, encoding: .utf8)
        for (identifier, path) in [
            (Bridge.app, "/Applications/StayUp.app"),
            (Bridge.service, "/Library/PrivilegedHelperTools/" + Bridge.service)
        ] {
            let location = URL(fileURLWithPath: base + path)
            var code: SecStaticCode?
            precondition(SecStaticCodeCreateWithPath(location as CFURL, [], &code) == errSecSuccess)
            precondition(Bridge.pinned(identifier, in: "") == nil)
            for candidate in [Bridge.app, Bridge.service] {
                let expression = Bridge.pinned(candidate, in: pins)!
                var requirement: SecRequirement?
                precondition(SecRequirementCreateWithString(expression as CFString, [], &requirement) == errSecSuccess)
                let valid = SecStaticCodeCheckValidity(code!, [], requirement) == errSecSuccess
                precondition(valid == (identifier == candidate), "Unexpected match for \(identifier)")
            }
        }
        print("Verified the installed app and helper against their respective code requirements.")
    }
}
