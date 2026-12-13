import Foundation

enum LyricsParser {
    static func parseLRC(_ raw: String) -> [LyricLine] {
        let pattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\](.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var lines: [LyricLine] = []
        for line in raw.components(separatedBy: .newlines) {
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            guard let match = regex.firstMatch(in: line, range: range) else { continue }

            func group(_ i: Int) -> String {
                guard let r = Range(match.range(at: i), in: line) else { return "" }
                return String(line[r])
            }

            let minutes = Double(group(1)) ?? 0
            let seconds = Double(group(2)) ?? 0
            let fraction = group(3)
            let millis: Double
            if fraction.isEmpty {
                millis = 0
            } else if fraction.count == 1 {
                millis = (Double(fraction) ?? 0) / 10
            } else if fraction.count == 2 {
                millis = (Double(fraction) ?? 0) / 100
            } else {
                millis = (Double(fraction.prefix(3)) ?? 0) / 1000
            }

            let text = stripEnhancedMarks(group(4))
            guard !text.isEmpty else { continue }
            lines.append(LyricLine(time: minutes * 60 + seconds + millis, text: text))
        }

        return lines.sorted { $0.time < $1.time }
    }

    /// Word-synced / enhanced LRC leaves `<mm:ss.xx>` marks inside the line.
    static func stripEnhancedMarks(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func plainToLines(_ raw: String) -> [LyricLine] {
        raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .enumerated()
            .map { LyricLine(time: Double($0.offset) * 4, text: $0.element) }
    }

    static func activeIndex(in lines: [LyricLine], at time: TimeInterval) -> Int {
        guard !lines.isEmpty else { return -1 }
        var low = 0
        var high = lines.count - 1
        var active = -1
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= time {
                active = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return active
    }
}
