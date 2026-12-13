import Foundation

enum LangDetect {
    private static let cyrillic = CharacterSet(charactersIn: "АаБбВвГгДдЕеЁёЖжЗзИиЙйКкЛлМмНнОоПпРрСсТтУуФфХхЦцЧчШшЩщЪъЫыЬьЭэЮюЯя")

    private enum Script {
        case chinese
        case cyrillic
        case latin
    }

    static func cyrillicRatio(_ text: String) -> Double {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard !letters.isEmpty else { return 0 }
        let cyr = letters.filter { cyrillic.contains($0) }.count
        return Double(cyr) / Double(letters.count)
    }

    static func chineseRatio(_ text: String) -> Double {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) || isCJK($0) }
        guard !letters.isEmpty else { return 0 }
        let han = letters.filter { isCJK($0) }.count
        return Double(han) / Double(letters.count)
    }

    static func direction(
        for text: String,
        mode: TranslationMode = TranslationDefaults.mode,
        chineseTarget: ChineseTarget = TranslationDefaults.chineseTarget
    ) -> TranslateDirection {
        switch dominantScript(in: text) {
        case .chinese:
            return chineseTarget == .russian ? .zhToRu : .zhToEn
        case .cyrillic:
            return mode == .chinese ? .ruToZh : .ruToEn
        case .latin:
            return mode == .chinese ? .enToZh : .enToRu
        }
    }

    static func alreadyInTarget(_ text: String, direction: TranslateDirection) -> Bool {
        let sample = String(text.prefix(800))
        let cyr = cyrillicRatio(sample)
        let han = chineseRatio(sample)
        switch direction {
        case .enToRu, .zhToRu:
            return cyr >= 0.35
        case .ruToEn, .zhToEn:
            return cyr <= 0.08 && han < 0.12
        case .enToZh, .ruToZh:
            return han >= 0.35
        case .none:
            return true
        }
    }

    static func usefulTranslation(original: String, translated: String) -> String? {
        let o = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = translated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if o.caseInsensitiveCompare(t) == .orderedSame { return nil }
        return t
    }

    private static func dominantScript(in text: String) -> Script {
        let sample = String(text.prefix(800))
        let han = chineseRatio(sample)
        if han >= 0.22 { return .chinese }
        let cyr = cyrillicRatio(sample)
        if cyr >= 0.35 { return .cyrillic }
        if cyr <= 0.08 { return .latin }
        return cyr > 0.2 ? .cyrillic : .latin
    }

    private static func isCJK(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v)
            || (0x3400...0x4DBF).contains(v)
            || (0xF900...0xFAFF).contains(v)
            || (0x3000...0x303F).contains(v)
            || (0x3040...0x30FF).contains(v)
    }
}
