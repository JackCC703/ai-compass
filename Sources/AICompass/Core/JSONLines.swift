import Darwin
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
        guard count > 0, maxBytes > 0, let fh = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? fh.close() }
        guard let size = (try? fh.seekToEnd()).map(Int.init), size > 0 else { return [] }

        let limit = min(size, maxBytes)
        var window = min(64 << 10, limit)
        while true {
            let lines = tailLines(fh: fh, size: size, bytes: window, count: count)
            if lines.count == count || window == limit {
                return lines
            }
            window += min(window * 3, limit - window)
        }
    }

    /// Splits the last `bytes` of an open file into whole lines.
    ///
    /// The read starts one byte before the window, so the first fragment is either the tail
    /// of a line we are not returning or an empty string: dropping it always leaves whole
    /// lines, even when the file has no trailing newline.
    private static func tailLines(fh: FileHandle, size: Int, bytes: Int, count: Int) -> [Data] {
        let start = max(0, size - bytes)
        let readStart = start > 0 ? start - 1 : start
        guard (try? fh.seek(toOffset: UInt64(readStart))) != nil,
              let data = try? fh.read(upToCount: size - readStart) else { return [] }

        // Find newlines in batches with the system byte search instead of subscripting
        // every byte through Data. Keep only a bounded set of ranges and copy at the end.
        let ranges = data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> [Range<Int>] in
            guard let base = buffer.baseAddress else { return [] }
            var offset = 0
            if start > 0 {
                guard let boundary = memchr(base, 0x0A, buffer.count) else { return [] }
                offset = base.distance(to: boundary) + 1
            }

            var result: [Range<Int>] = []
            while offset < buffer.count {
                let boundary = memchr(base + offset, 0x0A, buffer.count - offset)
                let end = boundary.map { base.distance(to: $0) } ?? buffer.count
                if offset < end { result.append(offset..<end) }
                if result.count - count >= count { result.removeFirst(count) }
                offset = end + 1
            }
            return Array(result.suffix(count))
        }
        return ranges.map { data.subdata(in: $0) }
    }
}
