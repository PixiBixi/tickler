import Foundation

/// Tells whether a reminder belongs to the repository of a session folder: same git root, or, outside a repository,
/// the same folder or one below it. Shared by the SessionStart digest and the status line.
struct RepositoryMatcher {
    let folder: String
    let root: String?
    private let lookup: (String) -> String?
    private let folderExists: (String) -> Bool
    private let cache = Cache()

    init(sessionFolder: String, gitRoot: @escaping (String) -> String?, folderExists: @escaping (String) -> Bool) {
        folder = (sessionFolder as NSString).standardizingPath
        lookup = gitRoot
        self.folderExists = folderExists
        root = gitRoot(folder)
        cache.roots[folder] = .some(root)
    }

    /// The repository's name, or the folder's when there is none.
    var name: String {
        ((root ?? folder) as NSString).lastPathComponent
    }

    func attached(_ reminder: Reminder) -> Bool {
        guard let cwd = reminder.cwd.map({ ($0 as NSString).standardizingPath }) else { return false }
        if let root {
            return gitRoot(cwd) == root
        }
        return folderExists(cwd) && (cwd == folder || cwd.hasPrefix(folder + "/"))
    }

    private func gitRoot(_ path: String) -> String? {
        if let cached = cache.roots[path] {
            return cached
        }
        let found = lookup(path)
        cache.roots[path] = .some(found)
        return found
    }

    private final class Cache: @unchecked Sendable {
        var roots: [String: String?] = [:]
    }
}
