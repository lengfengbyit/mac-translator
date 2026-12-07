import SwiftUI

struct LLMInterfacesPane: View {
    @ObservedObject var vm: SettingsViewModel
    @State private var draggingID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PaneHeader(
                title: "LLM 接口",
                detail: "OpenAI 兼容格式 · 按优先级依次调用，失败自动降级"
            )
            InfoBanner(text: "排序 ↑↓ 或拖拽序号 · 名称等失焦保存 · API 密钥点「修改」后保存才生效")

            // A plain ScrollView + VStack, NOT List. On macOS List is
            // NSTableView-backed: the first click selects the row and never
            // makes an embedded TextField first responder, so fields appear
            // unselectable and Cmd+V / Delete do nothing.
            ScrollView(.vertical) {
                VStack(spacing: 10) {
                    // Identity is the endpoint UUID, never the array index.
                    ForEach(vm.interfaces, id: \.id) { endpoint in
                        InterfaceCard(vm: vm, endpoint: endpoint, draggingID: $draggingID)
                            // Drop destination only. The drag source lives on
                            // the numbered badge inside the card so no drag
                            // recognizer covers any text field.
                            .onDrop(of: [.text], isTargeted: nil) { _ in
                                guard let from = draggingID, from != endpoint.id else { return false }
                                vm.moveInterface(id: from, before: endpoint.id)
                                draggingID = nil
                                return true
                            }
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 1)
            }
            .frame(height: 320)

            HStack(spacing: 10) {
                Button { vm.addInterface() } label: {
                    Label("添加接口", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Spacer(minLength: 6)

                Text("共 \(vm.interfaces.count) 个 · 启用 \(vm.interfaces.filter { $0.enabled }.count) 个")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            InfoBanner(text: "密钥以明文保存在本地 settings.json，界面仅显示遮罩；请勿放到共享或云同步目录。")
        }
        .padding(20)
    }
}

private struct InterfaceCard: View {
    @ObservedObject var vm: SettingsViewModel
    let endpoint: LLMInterface
    @Binding var draggingID: UUID?

    private enum Field: Hashable { case name, model, baseURL, apiKey }

    // Plain text fields keep local buffers: binding each keystroke straight
    // into the view model republishes `interfaces` (plus a JSON disk write)
    // on every character, which rebuilds every row and drops the field editor
    // mid-typing. These still commit on submit / focus loss.
    @State private var nameText: String
    @State private var modelText: String
    @State private var baseURLText: String

    // The API key is different: it is never saved or cleared by focus loss.
    // `keyDraft` is only filled when 修改 is tapped, and only written to the
    // store when 保存 is tapped. Losing focus keeps the draft untouched;
    // 取消 discards it; the stored key stays exactly as it was.
    @State private var keyDraft = ""
    @State private var isEditingKey = false
    @FocusState private var focused: Field?

    init(vm: SettingsViewModel, endpoint: LLMInterface, draggingID: Binding<UUID?>) {
        self.vm = vm
        self.endpoint = endpoint
        self._draggingID = draggingID
        self._nameText = State(initialValue: endpoint.name)
        self._modelText = State(initialValue: endpoint.model)
        self._baseURLText = State(initialValue: endpoint.baseURL)
    }

    /// Fresh value from the model, so a save is reflected immediately.
    private var current: LLMInterface {
        vm.interfaces.first(where: { $0.id == endpoint.id }) ?? endpoint
    }

    /// Position derived from the current array, never stored in view identity.
    private var index: Int {
        vm.interfaces.firstIndex(where: { $0.id == endpoint.id }) ?? 0
    }

    private var hasKey: Bool { !(current.apiKey ?? "").isEmpty }

    var body: some View {
        let position = index
        VStack(alignment: .leading, spacing: 9) {
            // Row 1: name and model are the same kind of field, on one line.
            HStack(alignment: .center, spacing: 9) {
                priorityBadge(position)

                TextField("名称", text: $nameText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .focused($focused, equals: .name)
                    .onSubmit { commitTextFields() }
                    .frame(width: 150)

                TextField("model", text: $modelText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .focused($focused, equals: .model)
                    .onSubmit { commitTextFields() }
                    .frame(width: 150)

                Spacer(minLength: 4)

                StatusPill(current.enabled ? "启用中" : "已停用", tone: current.enabled ? .ok : .off)

                VStack(spacing: 0) {
                    Button("↑") { vm.nudgeInterface(id: endpoint.id, direction: -1) }
                        .buttonStyle(.borderless)
                        .disabled(position == 0)
                    Button("↓") { vm.nudgeInterface(id: endpoint.id, direction: 1) }
                        .buttonStyle(.borderless)
                        .disabled(position == vm.interfaces.count - 1)
                }
                .frame(width: 20)

                Button {
                    Task { await vm.testInterface(endpoint) }
                } label: {
                    Image(systemName: vm.testingEndpointID == endpoint.id ? "hourglass" : "paperplane")
                }
                .buttonStyle(.borderless)
                .help("测试接口")
                .disabled(vm.testingEndpointID == endpoint.id)

                Button(role: .destructive, action: { vm.removeInterface(id: endpoint.id) }) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("删除接口")
            }

            // Row 2: both toggles together, on their own line.
            HStack(spacing: 20) {
                Toggle("启用", isOn: binding(\.enabled))
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Toggle("支持视觉（多模态 OCR）", isOn: binding(\.supportsVision))
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Spacer(minLength: 4)

                Text("优先级 #\(position + 1)")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
            }
            .padding(.leading, 34)

            Divider().padding(.vertical, 1)

            // Rows 3 & 4: address and key share the same input-row structure
            // and the same roundedBorder field style.
            inputRow(icon: "link", title: "地址") {
                TextField("https://api.xxx.com/v1", text: $baseURLText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5))
                    .focused($focused, equals: .baseURL)
                    .onSubmit { commitTextFields() }
            }

            inputRow(icon: "key.fill", title: "密钥") {
                if isEditingKey {
                    SecureField("输入或粘贴 API Key", text: $keyDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11.5))
                        .focused($focused, equals: .apiKey)

                    Button("保存") { commitKey() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                    Button("取消") { cancelKey() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                } else {
                    // Read-only field with the exact same look as 地址. Tapping
                    // it enters edit mode; typing is a no-op while masked.
                    TextField("", text: Binding(
                        get: { vm.maskedKey(for: endpoint.id) },
                        set: { _ in }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(hasKey ? .primary : .secondary)
                    .onTapGesture { beginKeyEdit() }

                    if hasKey {
                        StatusPill("已配置", tone: .ok)
                        Button("修改") { beginKeyEdit() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        Button(role: .destructive, action: { clearKey() }) {
                            Image(systemName: "xmark.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("清除 API 密钥")
                    } else {
                        Button("设置") { beginKeyEdit() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
            }

            if isEditingKey {
                Text("移开焦点不会保存或清除；只有点「保存」才写入本地配置。")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .padding(.leading, 56)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(current.enabled ? Color.accentColor.opacity(0.28) : Color.secondary.opacity(0.18),
                        lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            if current.enabled {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Color.accentColor)
                    .frame(width: 3)
                    .padding(.vertical, 12)
            }
        }
        .onChange(of: focused) { _ in
            // Only plain text fields auto-commit. The API key never commits
            // or clears here: it needs an explicit 保存 tap.
            commitTextFields()
        }
        .onDisappear { commitTextFields() }
    }

    private func priorityBadge(_ position: Int) -> some View {
        ZStack {
            Circle()
                .fill(current.enabled ? Color.accentColor : Color.secondary.opacity(0.45))
            Text("\(position + 1)")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: 25, height: 25)
        .onDrag {
            draggingID = endpoint.id
            return NSItemProvider(object: endpoint.id.uuidString as NSString)
        }
        .help("拖拽调整顺序")
    }

    /// Shared row layout for 地址 and 密钥 so the two fields are the same type.
    private func inputRow<Content: View>(icon: String, title: String,
                                         @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(width: 14)
            Text(title)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .frame(width: 52, alignment: .leading)
            content()
        }
    }

    // MARK: Key actions — explicit only

    private func beginKeyEdit() {
        keyDraft = current.apiKey ?? ""
        isEditingKey = true
        focused = .apiKey
    }

    private func commitKey() {
        guard vm.interfaces.contains(where: { $0.id == endpoint.id }) else { return }
        vm.saveAPIKey(keyDraft, for: endpoint.id)
        isEditingKey = false
        keyDraft = ""
        focused = nil
    }

    private func cancelKey() {
        isEditingKey = false
        keyDraft = ""
        focused = nil
    }

    private func clearKey() {
        vm.saveAPIKey("", for: endpoint.id)
        isEditingKey = false
        keyDraft = ""
        focused = nil
    }

    // MARK: Plain text fields

    /// Publishes buffered text only when it actually changed.
    private func commitTextFields() {
        guard var currentValue = vm.interfaces.first(where: { $0.id == endpoint.id }) else { return }
        guard currentValue.name != nameText
                || currentValue.model != modelText
                || currentValue.baseURL != baseURLText else { return }
        currentValue.name = nameText
        currentValue.model = modelText
        currentValue.baseURL = baseURLText
        vm.updateInterface(currentValue)
    }

    /// Reads/writes the freshest model value, avoiding stale copies that could
    /// overwrite another field when two controls change in sequence.
    private func binding<T>(_ keyPath: WritableKeyPath<LLMInterface, T>) -> Binding<T> {
        Binding(
            get: {
                (vm.interfaces.first(where: { $0.id == endpoint.id }) ?? endpoint)[keyPath: keyPath]
            },
            set: { value in
                guard var currentValue = vm.interfaces.first(where: { $0.id == endpoint.id }) else { return }
                currentValue[keyPath: keyPath] = value
                vm.updateInterface(currentValue)
            }
        )
    }
}
