#!/bin/zsh
# 离线验证运行脚本（无需 XCTest / Xcode）
# 用法：在 MacTranslator/ 目录下执行  zsh Tests/OfflineVerification/run.sh
set -o pipefail

cd "$(dirname "$0")/../.." || exit 1

SRC="Sources/MacTranslator"
OUT="/tmp/qa_offline_verification"

swiftc -target x86_64-apple-macosx13.0 \
  "$SRC/Core/Models/Enums.swift" \
  "$SRC/Core/Models/AppSettings.swift" \
  "$SRC/Core/Models/SpeechVoiceFamily.swift" \
  "$SRC/Core/Models/LLMInterface.swift" \
  "$SRC/Core/Models/TranslationModels.swift" \
  "$SRC/Core/Protocols/LLMProviding.swift" \
  "$SRC/Core/Protocols/PersistenceProtocols.swift" \
  "$SRC/Core/Extensions/String+Hash.swift" \
  "$SRC/Core/Extensions/Bundle+Info.swift" \
  "$SRC/Services/LLMGateway.swift" \
  "$SRC/Services/CacheService.swift" \
  "Tests/OfflineVerification/OfflineVerification.swift" \
  -o "$OUT"

if [ $? -ne 0 ]; then
  echo "编译失败"
  exit 1
fi

"$OUT"

# ===== 持久化验证（真实 Core Data，临时 sqlite）=====
PERSIST_OUT="/tmp/qa_persistence_verification"
swiftc -target x86_64-apple-macosx13.0 \
  "$SRC/Core/Models/Enums.swift" \
  "$SRC/Core/Models/AppSettings.swift" \
  "$SRC/Core/Models/SpeechVoiceFamily.swift" \
  "$SRC/Core/Models/LLMInterface.swift" \
  "$SRC/Core/Models/TranslationModels.swift" \
  "$SRC/Core/Protocols/PersistenceProtocols.swift" \
  "$SRC/Core/Extensions/Bundle+Info.swift" \
  "$SRC/Services/CoreDataStack.swift" \
  "$SRC/Services/HistoryStore.swift" \
  "Tests/OfflineVerification/PersistenceVerification.swift" \
  -o "$PERSIST_OUT"

if [ $? -ne 0 ]; then
  echo "持久化验证编译失败"
  exit 1
fi

"$PERSIST_OUT"

# ===== 窗口生命周期验证（本次崩溃根因回归）=====
WINDOW_OUT="/tmp/qa_window_lifecycle_verification"
swiftc -target x86_64-apple-macosx13.0 \
  -framework AppKit \
  "Tests/OfflineVerification/WindowLifecycleVerification.swift" \
  -o "$WINDOW_OUT"

if [ $? -ne 0 ]; then
  echo "窗口生命周期验证编译失败"
  exit 1
fi

"$WINDOW_OUT" "$PWD" || exit 1

# ===== 输入框焦点/粘贴验证（本次输入框 Bug 回归）=====
FOCUS_OUT="/tmp/qa_input_focus_verification"
swiftc -target x86_64-apple-macosx13.0 \
  "Tests/OfflineVerification/InputFocusVerification.swift" \
  -o "$FOCUS_OUT"

if [ $? -ne 0 ]; then
  echo "输入框焦点验证编译失败"
  exit 1
fi

"$FOCUS_OUT" "$PWD" || exit 1

# ===== 结果窗修复回归（透明度 / 关闭按钮 / 拖动 / 位置记忆）=====
PANEL_OUT="/tmp/qa_result_panel_verification"
swiftc -target x86_64-apple-macosx13.0 \
  "$SRC/Core/Models/Enums.swift" \
  "$SRC/Core/Models/AppSettings.swift" \
  "$SRC/Core/Models/SpeechVoiceFamily.swift" \
  "$SRC/Core/Models/LLMInterface.swift" \
  "$SRC/Core/Models/TranslationModels.swift" \
  "$SRC/Core/Protocols/PersistenceProtocols.swift" \
  "$SRC/Core/Extensions/Bundle+Info.swift" \
  "Tests/OfflineVerification/ResultPanelVerification.swift" \
  -o "$PANEL_OUT"

if [ $? -ne 0 ]; then
  echo "结果窗修复验证编译失败"
  exit 1
fi

"$PANEL_OUT" "$PWD" || exit 1

# ===== OCR 链路 + 结果页布局回归（权限 / ScreenCaptureKit / 阅读顺序 / 自适应高度）=====
OCR_OUT="/tmp/qa_ocr_layout_verification"
swiftc -target x86_64-apple-macosx13.0 \
  -framework Vision \
  "$SRC/Services/VisionOCRService.swift" \
  "Tests/OfflineVerification/OCRAndResultLayoutVerification.swift" \
  -o "$OCR_OUT"

if [ $? -ne 0 ]; then
  echo "OCR / 结果页布局验证编译失败"
  exit 1
fi

"$OCR_OUT" "$PWD" || exit 1

# ===== 朗读音色验证（源码断言）=====
VOICE_OUT="/tmp/qa_speech_voice_verification"
swiftc -target x86_64-apple-macosx13.0 \
  -parse-as-library \
  "Tests/OfflineVerification/SpeechVoiceVerification.swift" \
  -o "$VOICE_OUT"

if [ $? -ne 0 ]; then
  echo "朗读音色验证编译失败"
  exit 1
fi

"$VOICE_OUT" "$PWD" || exit 1

# ===== 朗读音色真机探针（真实系统语音表）=====
VOICE_PROBE_OUT="/tmp/qa_speech_voice_probe"
swiftc -parse-as-library -target x86_64-apple-macosx13.0 \
  -framework AppKit \
  "$SRC/Core/Models/SpeechVoiceFamily.swift" \
  "$SRC/Services/SpeechVoiceService.swift" \
  "Tests/OfflineVerification/SpeechVoiceProbe.swift" \
  -o "$VOICE_PROBE_OUT"

if [ $? -ne 0 ]; then
  echo "朗读音色真机探针编译失败"
  exit 1
fi

"$VOICE_PROBE_OUT" || exit 1

# ===== 朗读播放态验证（状态机 + 图标接线）=====
PLAYBACK_OUT="/tmp/qa_speech_playback_verification"
swiftc -parse-as-library -target x86_64-apple-macosx13.0 \
  -framework AppKit \
  "$SRC/Core/Models/SpeechVoiceFamily.swift" \
  "$SRC/Services/SpeechVoiceService.swift" \
  "Tests/OfflineVerification/SpeechPlaybackIndicatorVerification.swift" \
  -o "$PLAYBACK_OUT"

if [ $? -ne 0 ]; then
  echo "朗读播放态验证编译失败"
  exit 1
fi

"$PLAYBACK_OUT" "$PWD" || exit 1

# ===== 输入翻译验证（源码契约 + 旧 settings.json 真实解码）=====
INPUT_OUT="/tmp/qa_input_translate_verification"
swiftc -target x86_64-apple-macosx13.0 \
  "$SRC/Core/Models/Enums.swift" \
  "$SRC/Core/Models/SpeechVoiceFamily.swift" \
  "$SRC/Core/Models/LLMInterface.swift" \
  "$SRC/Core/Models/AppSettings.swift" \
  "Tests/OfflineVerification/InputTranslateVerification.swift" \
  -o "$INPUT_OUT"

if [ $? -ne 0 ]; then
  echo "输入翻译验证编译失败"
  exit 1
fi

"$INPUT_OUT" "$PWD" || exit 1

# ===== 目标语言切换验证（自动默认 + 结果窗改写 + 旧配置兼容）=====
TL_OUT="/tmp/qa_target_language_verification"
swiftc -target x86_64-apple-macosx13.0 \
  "$SRC/Core/Models/Enums.swift" \
  "$SRC/Core/Models/SpeechVoiceFamily.swift" \
  "$SRC/Core/Models/LLMInterface.swift" \
  "$SRC/Core/Models/AppSettings.swift" \
  "Tests/OfflineVerification/TargetLanguageVerification.swift" \
  -o "$TL_OUT"

if [ $? -ne 0 ]; then
  echo "目标语言验证编译失败"
  exit 1
fi

"$TL_OUT" "$PWD" || exit 1

# ===== LLM 接口设置验证（遮罩显示 + 显式保存契约）=====
LLM_OUT="/tmp/qa_llm_interface_settings_verification"
swiftc -target x86_64-apple-macosx13.0 \
  "$SRC/Core/Models/LLMInterface.swift" \
  "Tests/OfflineVerification/LLMInterfaceSettingsVerification.swift" \
  -o "$LLM_OUT"

if [ $? -ne 0 ]; then
  echo "LLM 接口设置验证编译失败"
  exit 1
fi

"$LLM_OUT" "$PWD" || exit 1

# ===== 输入翻译真机键盘探针（焦点 / 回车 / 输入法组合态）=====
INPUT_PROBE_OUT="/tmp/qa_input_focus_panel_probe"
swiftc -parse-as-library -target x86_64-apple-macosx13.0 \
  -framework AppKit \
  -framework SwiftUI \
  "$SRC/UI/Windows/BasePanel.swift" \
  "$SRC/UI/Views/ResultView.swift" \
  "Tests/OfflineVerification/InputFocusPanelProbe.swift" \
  -o "$INPUT_PROBE_OUT"

if [ $? -ne 0 ]; then
  echo "输入焦点探针编译失败"
  exit 1
fi

"$INPUT_PROBE_OUT" || exit 1

# ===== LLM 接口设置页离屏渲染探针（布局 / 遮罩显示）=====
LLM_PANE_OUT="/tmp/qa_llm_interfaces_pane_probe"
swiftc -parse-as-library -target x86_64-apple-macosx13.0 \
  -framework AppKit \
  -framework SwiftUI \
  "$SRC/UI/Shared/Components.swift" \
  "$SRC/UI/panes/LLMInterfacesPane.swift" \
  "Tests/OfflineVerification/LLMInterfacesPaneProbe.swift" \
  -o "$LLM_PANE_OUT"

if [ $? -ne 0 ]; then
  echo "LLM 接口设置页探针编译失败"
  exit 1
fi

"$LLM_PANE_OUT" || exit 1

# ===== 设置页 B 级统一风格渲染探针（OCR / 权限 / 快捷键）=====
SETTINGS_PANES_OUT="/tmp/qa_settings_panes_probe"
swiftc -parse-as-library -target x86_64-apple-macosx13.0 \
  -framework AppKit \
  -framework SwiftUI \
  "$SRC/UI/Shared/Components.swift" \
  "$SRC/UI/panes/OCRPane.swift" \
  "$SRC/UI/panes/PermissionPane.swift" \
  "$SRC/UI/panes/HotkeyPane.swift" \
  "Tests/OfflineVerification/SettingsPanesProbe.swift" \
  -o "$SETTINGS_PANES_OUT"

if [ $? -ne 0 ]; then
  echo "设置页渲染探针编译失败"
  exit 1
fi

"$SETTINGS_PANES_OUT" || exit 1
