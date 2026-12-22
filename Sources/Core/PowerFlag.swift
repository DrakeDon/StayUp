import Foundation

enum PowerIssue: LocalizedError {
    case busy, command, unknown

    var errorDescription: String? {
        switch self {
        case .busy: return "Another tool has already disabled sleep. Turn it off first."
        case .command: return "macOS could not change the sleep setting."
        case .unknown: return "Could not verify the Mac’s sleep setting."
        }
    }
}

enum PowerFlag {
    static func parse(_ text: String) throws -> Bool {
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.first == "SleepDisabled" else { continue }
            switch fields.dropFirst().first {
            case "1": return true
            case "0": return false
            default: throw PowerIssue.unknown
            }
        }
        // On a Mac where this preference has never been set, pmset omits the key.
        guard text.contains("System-wide power settings:") && text.contains("Currently in use:")
        else { throw PowerIssue.unknown }
        return false
    }
}
