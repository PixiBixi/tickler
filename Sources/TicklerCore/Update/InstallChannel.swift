import Foundation

/// How this install of Tickler was made: through the Homebrew cask or by hand.
public enum InstallChannel: String, Codable, Sendable {
    case homebrew
    case manual

    public static func detect(fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> InstallChannel {
        brewPrefix(fileExists: fileExists) == nil ? .manual : .homebrew
    }

    /// The Homebrew prefix holding the tickler cask: Apple Silicon first, then Intel.
    public static func brewPrefix(fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> String? {
        ["/opt/homebrew", "/usr/local"].first { fileExists("\($0)/Caskroom/tickler") }
    }
}
