import Foundation

// 目标语言切换验证：真实 AppSettings 解码 + 推断规则 + 源码契约。
// Compile with the real model files (see run.sh).

struct TLCheck {
    var pass = 0
    var fail = 0

    mutating func check(_ condition: Bool, _ label: String) {
        if condition {
            pass += 1
            print("PASS: \(label)")
        } else {
            fail += 1
            print("FAIL: \(label)")
        }
    }
}

private func source(_ path: String) -> String {
    (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
}

@main
struct TargetLanguageVerification {
    static func main() {
        let root = CommandLine.arguments.count > 1
            ? CommandLine.arguments[1]
            : FileManager.default.currentDirectoryPath
        let base = root + "/Sources/MacTranslator"
        var r = TLCheck()

        // MARK: A. 默认推断规则（真实 AppSettings）
        let auto = AppSettings.default
        r.check(auto.targetLanguageMode == .auto, "T1 默认策略为自动跟随原文")
        r.check(auto.targetLanguage == "简体中文", "T2 固定模式的备用值仍为简体中文（旧配置语义不变）")

        r.check(auto.resolvedTargetLanguage(sourceLanguage: "简体中文") == "English",
                "T3 原语言简体中文 → 默认英文")
        r.check(auto.resolvedTargetLanguage(sourceLanguage: "繁体中文") == "English",
                "T4 原语言繁体中文 → 默认英文")
        r.check(auto.resolvedTargetLanguage(sourceLanguage: "English") == "简体中文",
                "T5 原语言英文 → 默认中文")
        r.check(auto.resolvedTargetLanguage(sourceLanguage: "auto", text: "你好，世界") == "English",
                "T6 自动检测 + 中文原文 → 默认英文")
        r.check(auto.resolvedTargetLanguage(sourceLanguage: "auto", text: "Hello, world") == "简体中文",
                "T7 自动检测 + 英文原文 → 默认中文")
        r.check(auto.resolvedTargetLanguage(sourceLanguage: "auto", text: "こんにちは") == "简体中文",
                "T8 日文假名不误判为中文 → 默认中文")
        r.check(AppSettings.displaySourceLanguage("auto", text: "你好") == "简体中文",
                "T9 语言栏展示推断出的原文语言")

        var fixed = AppSettings.default
        fixed.targetLanguageMode = .fixed
        fixed.targetLanguage = "日本語"
        r.check(fixed.resolvedTargetLanguage(sourceLanguage: "简体中文", text: "你好") == "日本語",
                "T10 固定模式忽略原文，始终用配置目标语言")

        // MARK: B. 旧配置升级：缺 targetLanguageMode 不得清空密钥/接口
        do {
            var settingsToEncode = AppSettings.default
            settingsToEncode.resultOpacity = 0.55
            settingsToEncode.interfaces = []
            let data = try JSONEncoder().encode(settingsToEncode)
            guard var json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                r.check(false, "T11 构造旧版 JSON 失败")
                throw NSError(domain: "probe", code: 1)
            }
            json.removeValue(forKey: "targetLanguageMode")
            let legacyData = try JSONSerialization.data(withJSONObject: json)
            let decoded = try JSONDecoder().decode(AppSettings.self, from: legacyData)
            r.check(decoded.targetLanguageMode == .auto, "T11 旧配置缺字段时补出自动模式")
            r.check(decoded.resultOpacity == 0.55 && decoded.targetLanguage == "简体中文",
                    "T12 旧配置其余字段未被整体回退")
        } catch {
            r.check(false, "T11 旧版 settings.json 解码异常：\(error)")
        }

        do {
            let data = try JSONEncoder().encode(fixed)
            let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
            r.check(decoded.targetLanguageMode == .fixed && decoded.targetLanguage == "日本語",
                    "T13 手动指定模式可持久化并读回")
        } catch {
            r.check(false, "T13 新版 settings.json 往返失败：\(error)")
        }

        // MARK: C. UI / 管线源码契约
        let view = source("\(base)/UI/Views/ResultView.swift")
        r.check(view.contains("Menu {") && view.contains("vm.changeTargetLanguage(nil)") &&
                view.contains("ForEach(AppSettings.targetLanguageOptions"),
                "T14 结果窗语言栏提供目标语言菜单与「跟随原文」")
        r.check(view.contains("vm.inputMode || vm.result != nil"),
                "T15 输入态也显示语言栏，可先选语言再提交")

        let viewModel = source("\(base)/UI/Shared/ResultViewModel.swift")
        r.check(viewModel.contains("@Published var targetLanguageOverride: String?") &&
                viewModel.contains("func changeTargetLanguage(_ language: String?)") &&
                viewModel.contains("onTargetLanguageChange?(language)"),
                "T16 目标语言覆盖状态与回调接线")

        let coordinator = source("\(base)/App/AppCoordinator.swift")
        r.check(coordinator.contains("retranslate(targetLanguageOverride: language)"),
                "T17 选择语言后立即触发重译")
        r.check(coordinator.contains("request.targetLang = targetLanguageOverride") &&
                coordinator.contains("resolvedTargetLanguage(for: request.text)"),
                "T18 重译使用新目标语言；跟随原文时重新推断")
        r.check(coordinator.contains("targetOverride: resultWindow.viewModel.targetLanguageOverride"),
                "T19 输入翻译提交时也带上临时选中的目标语言")
        r.check(coordinator.contains("let usedTarget = result.targetLang ?? request.targetLang"),
                "T20 记录并展示实际使用的目标语言（含 OCR 识别后推断）")

        let ocr = source("\(base)/Services/OCRService.swift")
        r.check(ocr.contains("resolveTargetIfNeeded(&request)") &&
                ocr.contains("suggestedTargetLanguage"),
                "T21 OCR 识别完成后按原文挑默认目标语言")

        let gateway = source("\(base)/Services/LLMGateway.swift")
        r.check(gateway.contains("targetLang: req.targetLang"),
                "T22 网关把实际目标语言回传，避免缓存/重译错配")

        let cache = source("\(base)/Services/CacheService.swift")
        r.check(cache.contains("request.targetLang"),
                "T23 缓存键含目标语言，换语言不会命中旧译文")

        let pane = source("\(base)/UI/panes/GeneralPane.swift")
        let settingsVM = source("\(base)/UI/Shared/SettingsViewModel.swift")
        r.check(pane.contains("targetLanguageModeBinding") &&
                settingsVM.contains("func setTargetLanguageMode"),
                "T24 设置页可切换自动/固定模式")

        print("TargetLanguage: \(r.pass) passed, \(r.fail) failed")
        if r.fail > 0 { exit(1) }
    }
}
