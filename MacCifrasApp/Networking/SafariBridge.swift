import AppKit
import Foundation

enum SafariBridge {
    enum BridgeError: LocalizedError {
        case noURL
        case notCifraClub
        case appleScriptFailed(String)

        var errorDescription: String? {
            switch self {
            case .noURL:
                return "Não achei uma URL na aba atual do Safari."
            case .notCifraClub:
                return "A aba do Safari não é uma página do Cifra Club."
            case .appleScriptFailed(let message):
                return message
            }
        }
    }

    /// Returns the frontmost Safari tab URL, if available.
    static func frontTabURLString() throws -> String {
        let source = """
        tell application "Safari"
          if (count of windows) is 0 then return ""
          return URL of current tab of front window
        end tell
        """

        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            throw BridgeError.appleScriptFailed("Não foi possível criar o AppleScript.")
        }

        let result = script.executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String
                ?? "Permita Automação: Mac Cifras → Safari em Ajustes > Privacidade."
            throw BridgeError.appleScriptFailed(message)
        }

        let urlString = result.stringValue?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !urlString.isEmpty else {
            throw BridgeError.noURL
        }
        return urlString
    }

    static func frontCifraClubURLString() throws -> String {
        let urlString = try frontTabURLString()
        let lower = urlString.lowercased()
        guard lower.contains("cifraclub.com") else {
            throw BridgeError.notCifraClub
        }
        return urlString
    }
}
