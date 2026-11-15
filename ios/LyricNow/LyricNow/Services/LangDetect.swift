import Foundation

enum LangDetect {
    private static let cyrillic = CharacterSet(charactersIn: "АаБбВвГгДдЕеЁёЖжЗзИиЙйКкЛлМмНнОоПпРрСсТтУуФфХхЦцЧчШшЩщЪъЫыЬьЭэЮюЯя")

    static func cyrillicRatio(_ text: String) -> Double {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard !letters.isEmpty else { return 0 }
        let cyr = letters.filter { cyrillic.contains($0) }.count
        return Double(cyr) / Double(letters.count)
    }

    /// EN→RU if mostly Latin, RU→EN if mostly Cyrillic.
    static func direction(for text: String) -> TranslateDirection {
        let sample = String(text.prefix(800))
        let ratio = cyrillicRatio(sample)
        if ratio >= 0.35 { return .ruToEn }
        if ratio <= 0.08 { return .enToRu }
        return ratio > 0.2 ? .ruToEn : .enToRu
    }

    static func alreadyInTarget(_ text: String, direction: TranslateDirection) -> Bool {
        let ratio = cyrillicRatio(String(text.prefix(800)))
        switch direction {
        case .enToRu: return ratio >= 0.35
        case .ruToEn: return ratio <= 0.08
        case .none: return true
        }
    }

    static func usefulTranslation(original: String, translated: String) -> String? {
        let o = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = translated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if o.caseInsensitiveCompare(t) == .orderedSame { return nil }
        return t
    }
}
