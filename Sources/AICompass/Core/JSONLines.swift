import Foundation

/// JSON-lines reader that avoids loading whole files into memory.
///
/// Session logs here carry 6–13 KB lines (command output, token records, pasted files), so
/// a window sized in *bytes* silently returns a fraction of the lines a caller asked for.
/// Anything that says "the last N lines" counts lines, and grows the window until it has them.
enum JSONLines {
    static func read(path: String, tail: Int? = nil) -> [Data] {
        guard let tail else { return readWhole(path: path) }
        return readLastLines(path: path, count: tail)
    }

    /// Every line of the file. Only for callers that know the file is small.
    static func readWhole(path: String) -> [Data] {
        guard let fh = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? fh.close() }
        guard let data = try? fh.readToEnd() else { return [] }
        return data.split(separator: 0x0A, omittingEmptySubsequences: true).map { Data($0) }
    }

    /// Latest `count` whole lines, growing the window until it holds that many.
    static func readLastLines(path: String, count: Int, maxBytes: Int = 64 << 20) -> [Data] {
        guard count > 0, let fh = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? fh.close() }
        guard let size = (try? fh.seekToEnd()).map(Int.init), size > 0 else { return [] }

        var window = 64 << 10
        while true {
            let lines = tailLines(fh: fh, size: size, bytes: min(window, size))
            if lines.count >= count || window >= size || window >= maxBytes {
                return Array(lines.suffix(count))
            }
            window *= 4
        }
    }

    /// Splits the last `bytes` of an open file into whole lines.
    ///
    /// The read starts one byte before the window, so the first fragment is either the tail
    /// of a line we are not returning or an empty string: dropping it always leaves whole
    /// lines, even when the file has no trailing newline.
    static func tailLines(fh: FileHandle, size: Int, bytes: Int) -> [Data] {
        let start = max(0, size - bytes)
        let readStart = start > 0 ? start - 1 : start
        guard (try? fh.seek(toOffset: UInt64(readStart))) != nil,
              let data = try? fh.readToEnd() else { return [] }

        var parts = data.split(separator: 0x0A, omittingEmptySubsequences: false)
        if start > 0, !parts.isEmpty { parts.removeFirst() }
        return parts.filter { !$0.isEmpty }.map { Data($0) }
    }
}
