import AppKit
import Combine
import Foundation
import SwiftUI

@MainActor
final class ResultViewModel: ObservableObject {
    @Published var result: TranslationResult?
    @Published var errorMessage: String?
    @Published var progressText: String?
    @Published var clipboardWarning = ""
    @Published var isFavorite = false
    @Published var toastMessage = ""
    /// Pin keeps the panel on screen when the user clicks elsewhere.
    @Published var isPinned = false
    /// Collapses just the translated text, like the disclosure arrow in Bob.
    @Published var isCollapsed = false
    /// Shows a "open Screen Recording settings" call-to-action on errors.
    @Published var showsPermissionAction = false
    @Published var sourceLanguageLabel = "自动检测"
    @Published var targetLanguageLabel = AppSettings.defaultTargetLanguage
    /// nil = 跟随原文；非 nil = 用户在结果窗临时指定的目标语言。
    @Published var targetLanguageOverride: String?
    /// Live朗读 indicator. Only the card that started the utterance lights up.
    @Published private(set) var speakingTarget: SpeechPlaybackTarget?

    /// When true, the top card is an editable text view and the window is
    /// allowed to become key. Progress / error / translation states keep this
    /// flag, so a failed request never throws away what the user typed.
    @Published var inputMode = false
    /// Last submitted text; also used to seed the editor when re-opening.
    @Published var inputText = ""

    /// ID of the history record produced by this result, used by the favorite toggle.
    private(set) var recordID: UUID?

    /// Injected by ResultWindowController. Read on each朗读 so a Settings change
    /// applies immediately, even when this panel is already visible.
    var settingsStore: SettingsStoring?

    private var speechCancellable: AnyCancellable?

    var onCopy: (() -> Void)?
    var onCopyOriginal: (() -> Void)?
    var onFavorite: ((UUID) -> Void)?
    var onRetranslate: (() -> Void)?
    var onClose: (() -> Void)?
    var onPinChange: ((Bool) -> Void)?
    var onOpenPermissionSettings: (() -> Void)?
    /// Enter in the editable source card, or the "翻译" button.
    var onSubmitInput: ((String) -> Void)?
    /// Toolbar keyboard icon: switch an existing result into typing mode.
    var onStartInput: (() -> Void)?
    /// Language-bar target picker. nil means "跟随原文"; the coordinator
    /// re-runs the current translation with the chosen target language.
    var onTargetLanguageChange: ((String?) -> Void)?

    init() {
        // Mirrors the synthesizer's real state. A settings preview or a stop
        // from elsewhere also turns the result button back into a speaker.
        speechCancellable = Publishers.CombineLatest(
            SpeechVoiceService.shared.$isSpeaking,
            SpeechVoiceService.shared.$activeSpeechID
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] isSpeaking, activeID in
            guard let self else { return }
            if isSpeaking, let activeID,
               let target = SpeechPlaybackTarget(rawValue: activeID) {
                self.speakingTarget = target
            } else {
                self.speakingTarget = nil
            }
        }
    }

    func show(
        _ result: TranslationResult,
        recordID: UUID?,
        isFavorite: Bool,
        clipboardFallback: Bool,
        targetLanguage: String,
        sourceLanguage: String,
        preserveTargetOverride: Bool
    ) {
        if !preserveTargetOverride {
            // A brand-new translation starts from the auto default again.
            targetLanguageOverride = nil
        }
        targetLanguageLabel = targetLanguage
        sourceLanguageLabel = AppSettings.displaySourceLanguage(sourceLanguage, text: result.original)
        self.result = result
        self.recordID = recordID
        self.errorMessage = nil
        self.progressText = nil
        self.isFavorite = isFavorite
        self.isCollapsed = false
        self.showsPermissionAction = false
        self.clipboardWarning = clipboardFallback ? "本次取词使用模拟复制，已恢复原剪贴板" : ""
    }

    func showProgress(_ text: String) {
        progressText = text
        errorMessage = nil
        result = nil
        showsPermissionAction = false
    }

    func showError(_ message: String, needsPermissionSettings: Bool = false) {
        errorMessage = message
        progressText = nil
        result = nil
        showsPermissionAction = needsPermissionSettings
    }

    /// Opens (or re-opens) the editable card. `initialText` lets the toolbar
    /// carry an existing original into the editor for a quick correction.
    func showInput(initialText: String = "") {
        result = nil
        errorMessage = nil
        progressText = nil
        clipboardWarning = ""
        showsPermissionAction = false
        isCollapsed = false
        isFavorite = false
        recordID = nil
        inputMode = true
        inputText = initialText
    }

    /// Leaves typing mode without closing the window, e.g. when a selection
    /// hotkey fires while the input card is open.
    func endInputMode() {
        inputMode = false
        inputText = ""
    }

    func submitInput(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            toastMessage = "请先输入要翻译的文字"
            return
        }
        inputText = trimmed
        onSubmitInput?(trimmed)
    }

    func startInputAction() {
        onStartInput?()
    }

    /// Language-bar picker. Selecting a concrete language retranslates now;
    /// selecting nil restores the auto (source-driven) default and retranslates.
    func changeTargetLanguage(_ language: String?) {
        guard language != targetLanguageOverride else { return }
        targetLanguageOverride = language
        targetLanguageLabel = language ?? AppSettings.autoTargetLanguage
        toastMessage = language.map { "正在重新翻译为 \($0)…" } ?? "已恢复自动目标语言"
        onTargetLanguageChange?(language)
    }

    /// Input mode has no result yet, so the auto target is decided after submit.
    func prepareInputLanguages(sourceLanguage: String, text: String = "") {
        sourceLanguageLabel = AppSettings.displaySourceLanguage(sourceLanguage, text: text)
        if targetLanguageOverride == nil {
            targetLanguageLabel = text.isEmpty
                ? AppSettings.autoTargetLanguage
                : AppSettings.suggestedTargetLanguage(sourceLanguage: sourceLanguage, text: text)
        } else {
            targetLanguageLabel = targetLanguageOverride ?? AppSettings.autoTargetLanguage
        }
    }

    func clear() {
        result = nil
        errorMessage = nil
        progressText = nil
        clipboardWarning = ""
        isFavorite = false
        isCollapsed = false
        showsPermissionAction = false
        recordID = nil
        inputMode = false
        inputText = ""
        targetLanguageOverride = nil
        targetLanguageLabel = AppSettings.defaultTargetLanguage
        sourceLanguageLabel = "自动检测"
        // isPinned deliberately survives: it is a window-level preference,
        // not a property of one translation result.
    }

    func copyAction() {
        guard result != nil else { return }
        onCopy?()
        toastMessage = "已复制译文到剪贴板"
    }

    func copyOriginalAction() {
        guard result != nil else { return }
        onCopyOriginal?()
        toastMessage = "已复制原文到剪贴板"
    }

    func favoriteAction() {
        guard let recordID else { return }
        isFavorite.toggle()
        onFavorite?(recordID)
        toastMessage = isFavorite ? "已加入收藏" : "已取消收藏"
    }

    func retranslateAction() {
        onRetranslate?()
    }

    func closeAction() {
        onClose?()
    }

    func togglePinAction() {
        isPinned.toggle()
        onPinChange?(isPinned)
        toastMessage = isPinned ? "已固定窗口" : "已取消固定"
    }

    func toggleCollapsed() {
        isCollapsed.toggle()
    }

    func openPermissionSettingsAction() {
        onOpenPermissionSettings?()
    }

    /// Speaks the original or translated text with the user-chosen voice family.
    /// The old implementation grabbed the first en/zh voice in `availableVoices`,
    /// which on macOS 15 is a novelty effect voice ("Albert") for English.
    func speakAction(_ text: String, target: SpeechPlaybackTarget? = nil) {
        let family = SpeechVoiceFamily.from(settingsStore?.current.speechVoiceFamily)
        let started = SpeechVoiceService.shared.speak(
            text,
            family: family,
            id: target?.rawValue
        )
        if !started { speakingTarget = nil }
    }

    func isSpeaking(_ target: SpeechPlaybackTarget) -> Bool {
        speakingTarget == target
    }

    func stopSpeechAction() {
        SpeechVoiceService.shared.stop()
        speakingTarget = nil
    }
}
