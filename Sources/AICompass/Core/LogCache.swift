import Darwin

/// A provider owns this cache and accesses it only on the scan queue.
final class LogCache<Value> {
    private struct Revision: Equatable {
        let device: dev_t
        let inode: ino_t
        let size: off_t
        let modified: timespec
        let changed: timespec

        init?(path: String) {
            var info = stat()
            guard fstatat(AT_FDCWD, path, &info, 0) == 0 else { return nil }
            device = info.st_dev
            inode = info.st_ino
            size = info.st_size
            modified = info.st_mtimespec
            changed = info.st_ctimespec
        }

        static func == (lhs: Revision, rhs: Revision) -> Bool {
            lhs.device == rhs.device && lhs.inode == rhs.inode && lhs.size == rhs.size
                && lhs.modified.tv_sec == rhs.modified.tv_sec && lhs.modified.tv_nsec == rhs.modified.tv_nsec
                && lhs.changed.tv_sec == rhs.changed.tv_sec && lhs.changed.tv_nsec == rhs.changed.tv_nsec
        }
    }

    private var entries: [String: (revision: Revision, value: Value)] = [:]
    private var visited: Set<String> = []

    func read(path: String, load: () -> Value?) -> Value? {
        visited.insert(path)
        let revision = Revision(path: path)
        if let entry = entries[path], entry.revision == revision { return entry.value }
        entries.removeValue(forKey: path)

        let value = load()
        // A concurrent write can leave a partial line in the snapshot. Re-read next
        // scan so that snapshot never becomes the cached result for the newer file.
        if let value, let revision, revision == Revision(path: path) {
            entries[path] = (revision, value)
        }
        return value
    }

    func finishScan() {
        entries = entries.filter { visited.contains($0.key) }
        visited.removeAll(keepingCapacity: true)
    }
}
