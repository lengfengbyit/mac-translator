import Foundation
import SwiftUI

struct GeneralPane: View {
    @ObservedObject var vm: SettingsViewModel
    @State private var showClearConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                PaneHeader(title: "通用", detail: "翻译语言、结果窗外观与数据管理，修改即时保存")

                // 结果窗外观
                groupCard {
                    sectionTitle("结果窗外观")

                    settingRow(title: "背景不透明度",
                               detail: "数值越大背景越实，文字本身始终保持完全不透明") {
                        Text("\(Int((vm.settings.resultOpacity * 100).rounded()))%")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.accentColor)
                            .monospacedDigit()
                    }
                    Slider(value: resultOpacityBinding, in: AppSettings.resultOpacityRange, step: 0.01)
                        .frame(maxWidth: 440)
                        .padding(.horizontal, 2)

                    settingRow(title: "窗口位置",
                               detail: "拖动结果窗顶部标题栏即可移动，位置会自动记住") {
                        HStack(spacing: 6) {
                            Button("恢复默认") { vm.setResultOpacity(AppSettings.defaultResultOpacity) }
                                .buttonStyle(.borderless)
                                .font(.system(size: 10.5))
                            Button("重置位置") {
                                NotificationCenter.default.post(name: .resultPanelResetPosition, object: nil)
                            }
                            .buttonStyle(.borderless)
                            .font(.system(size: 10.5))
                        }
                    }
                }

                // 朗读音色
                groupCard {
                    sectionTitle("朗读音色")

                    settingRow(title: "音色",
                               detail: "朗读原文与译文都使用同一音色，并按文本语言自动匹配该音色的对应语种；已排除系统自带的特效音。") {
                        Picker("朗读音色", selection: speechVoiceBinding) {
                            ForEach(SpeechVoiceFamily.allCases) { family in
                                Text(family.displayName).tag(family.rawValue)
                            }
                        }
                        .frame(width: 220)
                    }
                    Text(SpeechVoiceFamily.from(vm.settings.speechVoiceFamily).detail)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)

                    settingRow(title: "试听", detail: nil) {
                        HStack(spacing: 6) {
                            Button("试听中文") { vm.previewSpeech(language: "zh") }
                                .buttonStyle(.borderless)
                                .font(.system(size: 10.5))
                            Button("试听英文") { vm.previewSpeech(language: "en") }
                                .buttonStyle(.borderless)
                                .font(.system(size: 10.5))
                        }
                    }
                }

                // 翻译语言
                groupCard {
                    sectionTitle("翻译语言")

                    VStack(alignment: .leading, spacing: 6) {
                        Text("目标语言策略")
                            .font(.system(size: 12, weight: .semibold))
                        Text("默认策略。自动模式下中文译成英文、英文及其他语言译成简体中文；也可以在结果窗的语言栏临时改语言并立即重译。")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                        Picker("", selection: targetLanguageModeBinding) {
                            ForEach(TargetLanguageMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text(vm.settings.targetLanguageMode.detail)
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                        if vm.settings.targetLanguageMode == .fixed {
                            Picker("固定目标语言", selection: targetLanguageBinding) {
                                ForEach(AppSettings.targetLanguageOptions, id: \.self) { language in
                                    Text(language).tag(language)
                                }
                            }
                            .frame(width: 220)
                        }
                    }

                    Divider()

                    settingRow(title: "源语言自动检测", detail: "关闭后可手动指定源语言") {
                        Toggle("", isOn: autoDetectBinding)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    if !vm.settings.sourceAutoDetect {
                        Picker("源语言", selection: sourceLanguageBinding) {
                            ForEach(AppSettings.sourceLanguageOptions.filter { $0 != "auto" }, id: \.self) { language in
                                Text(language).tag(language)
                            }
                        }
                        .frame(width: 220)
                    }

                    Divider()

                    settingRow(title: "结果缓存",
                               detail: "相同内容命中缓存，省钱提速并减少数据外发；缓存上限 500 条，LRU 淘汰。") {
                        Toggle("", isOn: cacheBinding)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }

                // 数据管理（危险操作独立成组）
                groupCard {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("清除历史与缓存")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.red)
                        Text("本地数据不会上传，清除后不可恢复")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Spacer()
                        Button("清除…") { showClearConfirm = true }
                            .buttonStyle(.borderless)
                            .font(.system(size: 10.5))
                            .foregroundColor(.red)
                    }
                }
            }
            .padding(20)
        }
        .alert("清除所有历史与缓存？", isPresented: $showClearConfirm) {
            Button("取消", role: .cancel) {}
            Button("清除", role: .destructive) { vm.clearAllData() }
        }
    }

    // MARK: Unified layout helpers

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func groupCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }

    private func settingRow<Content: View>(
        title: String,
        detail: String?,
        @ViewBuilder trailing: () -> Content
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                if let detail {
                    Text(detail)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }

    // MARK: Bindings

    private var targetLanguageBinding: Binding<String> {
        Binding(get: { vm.settings.targetLanguage }, set: { vm.setTargetLanguage($0) })
    }

    private var targetLanguageModeBinding: Binding<TargetLanguageMode> {
        Binding(get: { vm.settings.targetLanguageMode }, set: { vm.setTargetLanguageMode($0) })
    }

    private var autoDetectBinding: Binding<Bool> {
        Binding(get: { vm.settings.sourceAutoDetect }, set: { vm.setSourceAutoDetect($0) })
    }

    private var sourceLanguageBinding: Binding<String> {
        Binding(
            get: { vm.settings.sourceLanguage },
            set: { language in
                vm.setSourceAutoDetect(false)
                vm.updateSourceLanguage(language)
            }
        )
    }

    private var cacheBinding: Binding<Bool> {
        Binding(get: { vm.settings.cacheEnabled }, set: { vm.setCacheEnabled($0) })
    }

    private var resultOpacityBinding: Binding<Double> {
        Binding(get: { vm.settings.resultOpacity }, set: { vm.setResultOpacity($0) })
    }

    private var speechVoiceBinding: Binding<String> {
        Binding(get: { vm.settings.speechVoiceFamily }, set: { vm.setSpeechVoiceFamily($0) })
    }
}
