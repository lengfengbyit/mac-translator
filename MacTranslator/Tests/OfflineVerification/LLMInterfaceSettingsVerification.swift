import Foundation

// LLM 接口设置验证：遮罩显示规则 + 显式保存源码契约 + 旧配置兼容。
// Compile with the real LLMInterface.swift model (see run.sh).

struct LLMSettingCheck {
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
struct LLMInterfaceSettingsVerification {
    static func main() {
        let root = CommandLine.arguments.count > 1
            ? CommandLine.arguments[1]
            : FileManager.default.currentDirectoryPath
        let base = root + "/Sources/MacTranslator"
        var r = LLMSettingCheck()

        // MARK: A. 遮罩显示规则（真实模型）
        let unset = LLMInterface(apiKey: nil)
        r.check(unset.maskedAPIKey == "未设置", "L1 未设置密钥显示「未设置」")
        r.check(LLMInterface(apiKey: "").maskedAPIKey == "未设置", "L2 空串也视为未设置")

        let long = LLMInterface(apiKey: "sk-abcdefghijklmnopqrstuvwxyz")
        r.check(long.maskedAPIKey == "sk-a••••wxyz", "L3 长密钥显示前 4 后 4，中间遮罩")
        r.check(!long.maskedAPIKey.contains("ghijklmnopqrst"), "L4 密钥中段不泄露")

        let short = LLMInterface(apiKey: "abcd1234")
        r.check(short.maskedAPIKey == "ab••••34", "L5 8 位密钥按前 2 后 2 遮罩")

        // MARK: B. 密钥持久化不受影响
        do {
            let endpoint = LLMInterface(name: "GLM", apiKey: "sk-secret-value-123")
            let data = try JSONEncoder().encode(endpoint)
            let decoded = try JSONDecoder().decode(LLMInterface.self, from: data)
            r.check(decoded.apiKey == "sk-secret-value-123", "L6 密钥可正常持久化并读回")
            r.check(decoded.maskedAPIKey == "sk-s••••-123", "L7 读回后仍按遮罩展示")
        } catch {
            r.check(false, "L6 密钥持久化往返失败：\(error)")
        }

        // MARK: C. 源码契约：失焦不再自动保存/清除密钥
        let pane = source("\(base)/UI/panes/LLMInterfacesPane.swift")
        r.check(!pane.contains("commitAPIKey"), "L8 已移除失焦自动提交密钥的 commitAPIKey")
        r.check(!pane.contains("@State private var keyEdited"), "L9 已移除 keyEdited 草稿标记")
        r.check(!pane.contains("keyText = \"\""), "L10 不再在提交后清空密钥草稿变量")
        r.check(pane.contains("@State private var keyDraft") &&
                pane.contains("@State private var isEditingKey"),
                "L11 密钥使用显式草稿 + 编辑态")
        r.check(pane.contains("private func commitKey()") &&
                pane.contains("vm.saveAPIKey(keyDraft, for: endpoint.id)"),
                "L12 仅 commitKey 写入密钥草稿")
        r.check(pane.contains("private func cancelKey()") &&
                pane.contains("private func clearKey()"),
                "L13 提供取消与清除动作")
        r.check(pane.contains("Button(\"保存\") { commitKey() }") &&
                pane.contains("Button(\"取消\") { cancelKey() }"),
                "L14 编辑态提供保存/取消按钮")

        // onChange / onDisappear 只允许提交普通文本字段，不得触碰密钥
        let focusBlock = pane.components(separatedBy: ".onChange(of: focused)").dropFirst().first ?? ""
        let focusBody = String(focusBlock.prefix(300))
        r.check(focusBody.contains("commitTextFields()") && !focusBody.contains("commitKey") &&
                !focusBody.contains("cancelKey") && !focusBody.contains("clearKey"),
                "L15 焦点切换只提交普通字段，不动密钥")
        let disappearBlock = pane.components(separatedBy: ".onDisappear").dropFirst().first ?? ""
        let disappearBody = String(disappearBlock.prefix(120))
        r.check(disappearBody.contains("commitTextFields()") && !disappearBody.contains("commitKey"),
                "L16 视图消失也不提交/清除密钥")

        r.check(pane.contains("SecureField(\"输入或粘贴 API Key\""),
                "L17 编辑态使用 SecureField 密文输入")
        r.check(pane.contains("get: { vm.maskedKey(for: endpoint.id) }") &&
                pane.contains(".onTapGesture { beginKeyEdit() }"),
                "L18 非编辑态以只读输入框显示遮罩密钥，点击进编辑态")
        r.check(pane.contains("只有点「保存」才写入本地配置"),
                "L19 界面提示保存才生效")

        // MARK: D. 美化 + 交互约束
        r.check(pane.contains("ScrollView(.vertical)") && !pane.contains("List {"),
                "L20 保持普通 ScrollView，文本字段可编辑")
        r.check(pane.contains("RoundedRectangle(cornerRadius: 12") &&
                pane.contains("Color.accentColor.opacity(0.28)"),
                "L21 卡片圆角与启用态描边样式（统一 token 12）")
        r.check(pane.contains("Label(\"添加接口\", systemImage: \"plus.circle.fill\")"),
                "L22 添加接口按钮带图标")
        r.check(pane.contains("priorityBadge(position)") && pane.contains(".onDrag"),
                "L23 拖拽排序入口保留在序号徽标")


        // MARK: E. 控件类型统一
        r.check(pane.contains("inputRow(icon: \"link\", title: \"地址\")") &&
                pane.contains("inputRow(icon: \"key.fill\", title: \"密钥\")"),
                "L26 地址与密钥共用同一 inputRow 结构")
        r.check(pane.contains("private func inputRow<Content: View>") &&
                pane.contains(".textFieldStyle(.roundedBorder)"),
                "L27 地址与密钥输入框样式一致")
        r.check(pane.contains("TextField(\"名称\"") && pane.contains("TextField(\"model\"") &&
                pane.contains(".frame(width: 150)"),
                "L28 名称与模型同行同款输入框")
        r.check(pane.contains("Toggle(\"启用\"") && pane.contains("Toggle(\"支持视觉（多模态 OCR）\"") &&
                pane.contains("// Row 2: both toggles together, on their own line."),
                "L29 两个开关独立成行")

        // MARK: F. A 级统一风格：状态胶囊 / 左侧色条 / 密钥绿标
        r.check(pane.contains("StatusPill(current.enabled ? \"启用中\" : \"已停用\"") &&
                pane.contains("StatusPill(\"已配置\", tone: .ok)"),
                "L30 启用状态与密钥状态使用语义胶囊")
        r.check(pane.contains(".overlay(alignment: .leading)") &&
                pane.contains(".frame(width: 3)"),
                "L31 启用卡片有左侧强调色条")
        r.check(pane.contains(".frame(width: 52, alignment: .leading)"),
                "L32 标签列宽统一到 52")
        let components = source("\(base)/UI/Shared/Components.swift")
        r.check(components.contains("enum StatusTone") &&
                components.contains("struct StatusPill: View"),
                "L33 状态胶囊为共享组件")
        r.check(components.contains("struct PaneHeader: View") &&
                components.contains(".font(.system(size: 19, weight: .bold))"),
                "L34 标题字号统一到 19")

        let settingsVM = source("\(base)/UI/Shared/SettingsViewModel.swift")
        r.check(settingsVM.contains("return endpoint.maskedAPIKey") &&
                !settingsVM.contains("return \"sk-****\""),
                "L24 VM 委托真实遮罩规则，不再固定 sk-****")

        let model = source("\(base)/Core/Models/LLMInterface.swift")
        r.check(model.contains("String(key.prefix(4)) + \"••••\" + String(key.suffix(4))"),
                "L25 模型遮罩规则：前 4 后 4")

        print("LLMInterfaceSettings: \(r.pass) passed, \(r.fail) failed")
        if r.fail > 0 { exit(1) }
    }
}
