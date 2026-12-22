import Foundation

@objc(StayUpChannel) protocol Channel {
    func send(_ data: Data, withReply reply: @escaping (Data) -> Void)
}

enum Bridge {
    static let app = "com.drakedon.StayUp"
    #if INSTALLER_BUILD
    static let packaged = true
    static let service = app + ".InstalledHelper"
    #else
    static let packaged = false
    static let service = app + ".Helper"
    #endif

    // The installer owns these files. Only accept two SHA-256 CodeDirectory
    // identifiers (one per architecture), never arbitrary requirement syntax.
    static let manifest = "/Library/PrivilegedHelperTools/com.drakedon.StayUp.identities"
    static let identities: String? = {
        guard packaged,
              let info = try? FileManager.default.attributesOfItem(atPath: manifest),
              info[.type] as? FileAttributeType == .typeRegular,
              info[.ownerAccountID] as? Int == 0,
              let mode = info[.posixPermissions] as? Int, mode & 0o022 == 0
        else { return nil }
        return try? String(contentsOfFile: manifest, encoding: .utf8)
    }()

    static func pinned(_ identifier: String, in text: String) -> String? {
        guard identifier == app || identifier == service else { return nil }
        let hashes: [String] = text.split(separator: "\n").compactMap { entry in
            let fields = entry.split(separator: " ")
            guard fields.count == 2, fields[0] == identifier,
                  fields[1].utf8.count == 40, fields[1].allSatisfy({ $0.isASCII && $0.isHexDigit })
            else { return nil }
            return String(fields[1])
        }
        guard hashes.count == 2, hashes[0] != hashes[1] else { return nil }
        let pins = hashes.map { "cdhash H\"\($0)\"" }.joined(separator: " or ")
        return "identifier \"\(identifier)\" and (\(pins))"
    }

    static var configured: Bool {
        if !packaged { return !Build.team.isEmpty }
        guard let identities else { return false }
        return pinned(app, in: identities) != nil && pinned(service, in: identities) != nil
    }

    static func requirement(for identifier: String) -> String {
        if packaged { return pinned(identifier, in: identities ?? "") ?? "never" }
        return "anchor apple generic and identifier \"\(identifier)\" and certificate leaf[subject.OU] = \"\(Build.team)\" and !(entitlement[\"com.apple.security.get-task-allow\"] exists)"
    }

    static let epoch = ContinuousClock.now
    static var now: TimeInterval {
        let value = epoch.duration(to: .now).components
        return Double(value.seconds) + Double(value.attoseconds) / 1e18
    }
}
