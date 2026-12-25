import Foundation

/// Reads the small files Tickler looks into (shell files, session records) and skips anything larger:
/// a name match alone must not pull a disk image or an archive into memory.
enum BoundedFile {
    static let defaultLimit = 1 << 20

    static func data(at url: URL, limit: Int = defaultLimit) -> Data? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else { return nil }
        return try? Data(contentsOf: url)
    }

    static func text(at url: URL, limit: Int = defaultLimit) -> String? {
        data(at: url, limit: limit).flatMap { String(data: $0, encoding: .utf8) }
    }
}
