import Foundation

/// A single global hotkey binding. Modifiers are Carbon modifier masks.
struct HotkeyBinding: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let selectionDefault = HotkeyBinding(
        keyCode: 2,   // kVK_ANSI_D
        modifiers: 2048  // optionKey
    )
    static let ocrDefault = HotkeyBinding(
        keyCode: 1,   // kVK_ANSI_S
        modifiers: 2048 | 512  // optionKey | shiftKey
    )
    static let inputDefault = HotkeyBinding(
        keyCode: 34,  // kVK_ANSI_I
        modifiers: 2048 | 512  // optionKey | shiftKey -> ⌥⇧I
    )

    /// Human readable form, e.g. "⌥⇧S".
    var displayString: String {
        var parts: [String] = []
        if modifiers & 512 != 0 { parts.append("⇧") }
        if modifiers & 2048 != 0 { parts.append("⌥") }
        if modifiers & 4096 != 0 { parts.append("⌘") }
        if modifiers & 256 != 0 { parts.append("⌃") }
        parts.append(Self.keyCodeLabel(keyCode))
        return parts.joined()
    }

    private static func keyCodeLabel(_ code: UInt32) -> String {
        let mapping: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 31: "O", 32: "U", 34: "I", 35: "P", 37: "L",
            38: "J", 39: "K", 40: ";", 49: "空格", 123: "←", 124: "→",
            125: "↓", 126: "↑"
        ]
        return mapping[code] ?? "键码\(code)"
    }
}

/// All configurable hotkeys. Decoding is tolerant on purpose: settings.json
/// written by an older build has no `input` key, and a strict synthesized
/// decoder would throw, discard the WHOLE AppSettings (including API keys)
/// and silently reset the user's configuration.
struct HotkeyBindings: Codable, Equatable {
    var selection: HotkeyBinding
    var ocr: HotkeyBinding
    var input: HotkeyBinding

    static let `default` = HotkeyBindings(
        selection: .selectionDefault,
        ocr: .ocrDefault,
        input: .inputDefault
    )

    init(
        selection: HotkeyBinding = .selectionDefault,
        ocr: HotkeyBinding = .ocrDefault,
        input: HotkeyBinding = .inputDefault
    ) {
        self.selection = selection
        self.ocr = ocr
        self.input = input
    }

    private enum CodingKeys: String, CodingKey {
        case selection, ocr, input
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        selection = try c.decodeIfPresent(HotkeyBinding.self, forKey: .selection) ?? .selectionDefault
        ocr = try c.decodeIfPresent(HotkeyBinding.self, forKey: .ocr) ?? .ocrDefault
        input = try c.decodeIfPresent(HotkeyBinding.self, forKey: .input) ?? .inputDefault
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(selection, forKey: .selection)
        try c.encode(ocr, forKey: .ocr)
        try c.encode(input, forKey: .input)
    }
}

/// Application-wide configuration. Persisted as JSON by SettingsStore.
struct AppSettings: Codable, Equatable {
    var targetLanguage: String
    /// auto: 按原文语言挑默认目标语言；fixed: 沿用 targetLanguage。
    var targetLanguageMode: TargetLanguageMode
    var sourceLanguage: String
    var sourceAutoDetect: Bool
    var ocrMode: OCRMode
    var cacheEnabled: Bool
    var timeoutSeconds: Int
    var hotkeys: HotkeyBindings
    var interfaces: [LLMInterface]
    var maxCacheEntries: Int
    var historyRetentionLimit: Int
    /// Opacity of the floating result window background (0.35...1.0).
    /// Text is always drawn fully opaque; only the backdrop is affected.
    var resultOpacity: Double
    /// Raw value of SpeechVoiceFamily used for the 朗读 buttons.
    var speechVoiceFamily: String

    static let defaultTargetLanguage = "简体中文"
    /// 结果窗菜单里的「跟随原文」选项；选中后恢复自动推断。
    static let autoTargetLanguage = "自动（跟随原文）"
    static let targetLanguageOptions = ["简体中文", "繁体中文", "English", "日本語"]
    static let sourceLanguageOptions = ["auto", "简体中文", "繁体中文", "English", "日本語"]
    static let defaultResultOpacity: Double = 1.0
    static let resultOpacityRange: ClosedRange<Double> = 0.35...1.0

    static let `default` = AppSettings(
        targetLanguage: defaultTargetLanguage,
        targetLanguageMode: .auto,
        sourceLanguage: "auto",
        sourceAutoDetect: true,
        ocrMode: .localVision,
        cacheEnabled: true,
        timeoutSeconds: 20,
        hotkeys: .default,
        interfaces: [],
        maxCacheEntries: 500,
        historyRetentionLimit: 500,
        resultOpacity: defaultResultOpacity,
        speechVoiceFamily: SpeechVoiceFamily.default.rawValue
    )

    private enum CodingKeys: String, CodingKey {
        case targetLanguage, targetLanguageMode, sourceLanguage, sourceAutoDetect, ocrMode
        case cacheEnabled, timeoutSeconds, hotkeys, interfaces
        case maxCacheEntries, historyRetentionLimit, resultOpacity
        case speechVoiceFamily
    }

    init(
        targetLanguage: String = AppSettings.defaultTargetLanguage,
        targetLanguageMode: TargetLanguageMode = .auto,
        sourceLanguage: String = "auto",
        sourceAutoDetect: Bool = true,
        ocrMode: OCRMode = .localVision,
        cacheEnabled: Bool = true,
        timeoutSeconds: Int = 20,
        hotkeys: HotkeyBindings = .default,
        interfaces: [LLMInterface] = [],
        maxCacheEntries: Int = 500,
        historyRetentionLimit: Int = 500,
        resultOpacity: Double = AppSettings.defaultResultOpacity,
        speechVoiceFamily: String = SpeechVoiceFamily.default.rawValue
    ) {
        self.targetLanguage = targetLanguage
        self.targetLanguageMode = targetLanguageMode
        self.sourceLanguage = sourceLanguage
        self.sourceAutoDetect = sourceAutoDetect
        self.ocrMode = ocrMode
        self.cacheEnabled = cacheEnabled
        self.timeoutSeconds = max(1, timeoutSeconds)
        self.hotkeys = hotkeys
        self.interfaces = interfaces
        self.maxCacheEntries = max(1, maxCacheEntries)
        self.historyRetentionLimit = max(1, historyRetentionLimit)
        self.resultOpacity = min(max(resultOpacity, AppSettings.resultOpacityRange.lowerBound),
                                 AppSettings.resultOpacityRange.upperBound)
        // Unknown / stale values (e.g. a voice removed by a macOS update) fall
        // back to the recommended family instead of silently selecting nothing.
        self.speechVoiceFamily = SpeechVoiceFamily.from(speechVoiceFamily).rawValue
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            targetLanguage: try c.decodeIfPresent(String.self, forKey: .targetLanguage)
                ?? AppSettings.defaultTargetLanguage,
            targetLanguageMode: try c.decodeIfPresent(TargetLanguageMode.self, forKey: .targetLanguageMode)
                ?? .auto,
            sourceLanguage: try c.decodeIfPresent(String.self, forKey: .sourceLanguage) ?? "auto",
            sourceAutoDetect: try c.decodeIfPresent(Bool.self, forKey: .sourceAutoDetect) ?? true,
            ocrMode: try c.decodeIfPresent(OCRMode.self, forKey: .ocrMode) ?? .localVision,
            cacheEnabled: try c.decodeIfPresent(Bool.self, forKey: .cacheEnabled) ?? true,
            timeoutSeconds: try c.decodeIfPresent(Int.self, forKey: .timeoutSeconds) ?? 20,
            hotkeys: try c.decodeIfPresent(HotkeyBindings.self, forKey: .hotkeys) ?? .default,
            interfaces: try c.decodeIfPresent([LLMInterface].self, forKey: .interfaces) ?? [],
            maxCacheEntries: try c.decodeIfPresent(Int.self, forKey: .maxCacheEntries) ?? 500,
            historyRetentionLimit: try c.decodeIfPresent(Int.self, forKey: .historyRetentionLimit) ?? 500,
            resultOpacity: try c.decodeIfPresent(Double.self, forKey: .resultOpacity)
                ?? AppSettings.defaultResultOpacity,
            speechVoiceFamily: try c.decodeIfPresent(String.self, forKey: .speechVoiceFamily)
                ?? SpeechVoiceFamily.default.rawValue
        )
    }

    /// Source language actually sent in the prompt.
    var effectiveSourceLanguage: String {
        sourceAutoDetect ? "auto" : sourceLanguage
    }

    /// 默认目标语言。固定模式直接用配置值；自动模式按原文语言推断：
    /// 中文 → English，英文/其他 → 简体中文。
    func resolvedTargetLanguage(sourceLanguage: String, text: String = "") -> String {
        switch targetLanguageMode {
        case .fixed:
            return targetLanguage
        case .auto:
            return Self.suggestedTargetLanguage(sourceLanguage: sourceLanguage, text: text)
        }
    }

    static func suggestedTargetLanguage(sourceLanguage: String, text: String = "") -> String {
        let source = sourceLanguage == "auto" ? (detectedLanguage(from: text) ?? "") : sourceLanguage
        return chineseLanguages.contains(source) ? "English" : defaultTargetLanguage
    }

    /// 语言栏展示用：自动检测时给出本地推断结果，让用户看清「原文 → 译文」方向。
    static func displaySourceLanguage(_ sourceLanguage: String, text: String) -> String {
        if sourceLanguage != "auto" { return sourceLanguage }
        return detectedLanguage(from: text) ?? "自动检测"
    }

    private static let chineseLanguages = ["简体中文", "繁体中文"]

    /// 轻量中/英/日判定，只用于挑默认目标语言和界面展示，不写入请求。
    /// 真正的语义理解仍由 LLM 完成，所以日文假名优先于汉字。
    private static func detectedLanguage(from text: String) -> String? {
        var hasHan = false
        var hasKana = false
        var hasLatin = false
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if (0x3040...0x30FF).contains(value) {
                hasKana = true
            } else if (0x3400...0x4DBF).contains(value) || (0x4E00...0x9FFF).contains(value) {
                hasHan = true
            } else if (0x41...0x5A).contains(value) || (0x61...0x7A).contains(value) {
                hasLatin = true
            }
        }
        if hasKana { return "日本語" }
        if hasHan { return "简体中文" }
        if hasLatin { return "English" }
        return nil
    }
}
