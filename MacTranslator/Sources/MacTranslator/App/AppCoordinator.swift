import Foundation
import SwiftUI

/// Composition of selection/OCR/typed input -> gateway -> floating result -> history.
@MainActor
final class AppCoordinator {
    private enum LastAction {
        case selection
        case ocr
        case input
    }

    private let gateway: LLMProviding
    private let selector: TextSelecting
    private let ocrService: OCRServing
    private let historyStore: HistoryStoring
    private let settingsStore: SettingsStoring
    private let permissions: PermissionService
    private let resultWindow: ResultWindowController

    private var currentToken: CancellationTokenSource?
    private var lastRequest: TranslateRequest?
    private var lastAction: LastAction?

    init(
        gateway: LLMProviding,
        selector: TextSelecting,
        ocrService: OCRServing,
        historyStore: HistoryStoring,
        settingsStore: SettingsStoring,
        permissions: PermissionService,
        resultWindow: ResultWindowController
    ) {
        self.gateway = gateway
        self.selector = selector
        self.ocrService = ocrService
        self.historyStore = historyStore
        self.settingsStore = settingsStore
        self.permissions = permissions
        self.resultWindow = resultWindow

        resultWindow.onToggleFavorite = { [weak self] recordID in
            try? self?.historyStore.toggleFavorite(id: recordID)
        }
        resultWindow.onRetranslate = { [weak self] in
            Task { await self?.retranslate() }
        }
        resultWindow.onSubmitInput = { [weak self] text in
            Task { await self?.submitInput(text) }
        }
        resultWindow.onTargetLanguageChange = { [weak self] language in
            Task { await self?.retranslate(targetLanguageOverride: language) }
        }
    }

    // MARK: Entry points

    func handleSelection() async {
        await handleSelection(forceFresh: false)
    }

    func handleOCR() async {
        await handleOCR(forceFresh: false)
    }

    /// Opens the result window in typing mode. No permission or selection is
    /// needed: the panel becomes key so the editable source card can receive
    /// keystrokes, then Enter submits through the normal translation pipeline.
    func handleInput() {
        resultWindow.showInput()
    }

    func submitInput(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let request = makeRequest(
            text: trimmed,
            sourceType: .input,
            forceFresh: false,
            targetOverride: resultWindow.viewModel.targetLanguageOverride
        )
        await execute(request, clipboardFallback: false, action: .input)
    }

    func retranslate() async {
        await retranslate(targetLanguageOverride: resultWindow.viewModel.targetLanguageOverride)
    }

    /// `targetLanguageOverride == nil` means "跟随原文": resolve again from the
    /// original text instead of reusing whatever language was last sent.
    private func retranslate(targetLanguageOverride: String?) async {
        guard let lastRequest, let lastAction else {
            // 输入态还没提交过内容：目标语言已记在 VM，提交时生效。
            resultWindow.viewModel.toastMessage = "目标语言已更新，提交后生效"
            return
        }
        switch lastAction {
        case .selection, .input:
            var request = lastRequest
            request.targetLang = targetLanguageOverride
                ?? resolvedTargetLanguage(for: request.text)
            request.forceFresh = true
            await execute(
                request,
                clipboardFallback: false,
                action: lastAction,
                preserveTargetOverride: true
            )
        case .ocr:
            await handleOCR(
                forceFresh: true,
                targetOverride: targetLanguageOverride,
                preserveTargetOverride: true
            )
        }
    }

    private func resolvedTargetLanguage(for text: String) -> String {
        let settings = settingsStore.current
        return settings.resolvedTargetLanguage(
            sourceLanguage: settings.effectiveSourceLanguage,
            text: text
        )
    }

    func cancel() {
        currentToken?.cancel()
        gateway.cancelActiveTask()
        resultWindow.showError("已取消本次翻译")
    }

    func toggleFavorite(id: UUID) {
        try? historyStore.toggleFavorite(id: id)
    }

    // MARK: Internals

    private func handleOCR(
        forceFresh: Bool,
        targetOverride: String? = nil,
        preserveTargetOverride: Bool = false
    ) async {
        let status = permissions.status(type: .screenRecording)
        guard status.isGranted else {
            permissions.requestIfNeeded(type: .screenRecording)
            resultWindow.showError(
                OCRServiceError.screenRecordingDenied.errorDescription ?? "需授予屏幕录制权限后才能使用 OCR",
                needsPermissionSettings: true
            )
            return
        }

        // Keep the floating result out of the way while the dimming overlay is
        // up: showing it first used to put a 440x470 panel behind a
        // screenSaver-level overlay and its global click monitor could clear
        // the in-flight progress state mid-selection.
        resultWindow.close()
        let request = makeRequest(
            text: "",
            sourceType: .ocr,
            forceFresh: forceFresh,
            targetOverride: targetOverride
        )
        do {
            resultWindow.showProgress("正在识别文字…", present: false)
            let result = try await ocrService.recognizeAndTranslate(
                mode: settingsStore.current.ocrMode,
                req: request,
                progress: { [weak self] index, total, name in
                    Task { @MainActor in
                        self?.resultWindow.showProgress("正在尝试第 \(index)/\(total) 个接口：\(name)")
                    }
                }
            )
            finish(
                result,
                request: request,
                clipboardFallback: false,
                action: .ocr,
                preserveTargetOverride: preserveTargetOverride
            )
        } catch {
            handleError(error)
        }
    }

    private func handleSelection(forceFresh: Bool) async {
        // A selection hotkey pressed while the input card is open switches the
        // panel back to a non-focus-stealing, read-only result window.
        resultWindow.endInputMode()
        resultWindow.showProgress("正在获取选中文本…")
        let selection = await selector.selectText()
        guard !selection.isEmpty else {
            resultWindow.showError("无法获取选中文本，请尝试 OCR 翻译或输入翻译")
            return
        }
        let request = makeRequest(
            text: selection.text,
            sourceType: .selection,
            forceFresh: forceFresh
        )
        await execute(request, clipboardFallback: selection.usedClipboardFallback, action: .selection)
    }

    private func makeRequest(
        text: String,
        sourceType: SourceType,
        forceFresh: Bool,
        targetOverride: String? = nil
    ) -> TranslateRequest {
        let settings = settingsStore.current
        let source = settings.effectiveSourceLanguage
        let isOCR = sourceType == .ocr
        let autoTarget = settings.targetLanguageMode == .auto && targetOverride == nil
        return TranslateRequest(
            text: text,
            sourceLang: source,
            targetLang: targetOverride ?? settings.resolvedTargetLanguage(
                sourceLanguage: source,
                text: text
            ),
            sourceType: sourceType,
            forceFresh: forceFresh,
            // OCR 截图时还没有原文，等识别完成再按文字挑默认目标语言。
            resolveTargetFromRecognizedText: isOCR && autoTarget
        )
    }

    private func execute(
        _ request: TranslateRequest,
        clipboardFallback: Bool,
        action: LastAction,
        preserveTargetOverride: Bool = false
    ) async {
        let token = CancellationTokenSource()
        currentToken = token
        do {
            let result = try await gateway.translate(
                request,
                progress: { [weak self] index, total, name in
                    Task { @MainActor in
                        self?.resultWindow.showProgress("正在尝试第 \(index)/\(total) 个接口：\(name)")
                    }
                },
                cancel: token
            )
            finish(
                result,
                request: request,
                clipboardFallback: clipboardFallback,
                action: action,
                preserveTargetOverride: preserveTargetOverride
            )
        } catch {
            handleError(error)
        }
    }

    private func finish(
        _ result: TranslationResult,
        request: TranslateRequest,
        clipboardFallback: Bool,
        action: LastAction,
        preserveTargetOverride: Bool
    ) {
        let record = HistoryRecord(
            original: result.original,
            translated: result.translated,
            sourceType: result.sourceType,
            interfaceName: result.llmLabel,
            degradedFrom: result.degradedFromName,
            isFavorite: false,
            ocrMode: action == .ocr ? settingsStore.current.ocrMode : nil
        )
        try? historyStore.save(record)
        // Remember the language actually used, not whatever the Settings pane
        // happens to say now: retranslate must repeat the same translation.
        let usedTarget = result.targetLang ?? request.targetLang
        lastRequest = TranslateRequest(
            requestId: UUID(),
            text: result.original,
            sourceLang: request.sourceLang,
            targetLang: usedTarget,
            sourceType: result.sourceType,
            forceFresh: false
        )
        lastAction = action
        resultWindow.show(
            result,
            recordID: record.id,
            isFavorite: false,
            clipboardFallback: clipboardFallback,
            targetLanguage: usedTarget,
            sourceLanguage: request.sourceLang,
            preserveTargetOverride: preserveTargetOverride
        )
    }

    private func handleError(_ error: Error) {
        let needsSettings = (error as? OCRServiceError)?.isPermissionIssue ?? false
        let message: String
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            message = description
        } else {
            message = "翻译失败：\(error.localizedDescription)"
        }
        resultWindow.showError(message, needsPermissionSettings: needsSettings)
    }
}
