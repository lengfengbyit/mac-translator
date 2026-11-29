import AppKit
import Foundation

// Regression for the live朗读 indicator:
//   1. the synthesizer publishes real start/stop state with a caller token
//   2. stale "didFinish" callbacks from an interrupted utterance are ignored
//   3. result buttons light up only for the card that started playback
//   4. tapping a playing speaker stops it, and macOS 14+ animates the waves
// Run via Tests/OfflineVerification/run.sh.
final class PlaybackCounter {
    var pass = 0
    var fail = 0
    func check(_ condition: Bool, _ label: String) {
        if condition {
            pass += 1
            print("PASS: \(label)")
        } else {
            fail += 1
            print("FAIL: \(label)")
        }
    }
}

@main
struct SpeechPlaybackIndicatorVerification {
    @MainActor
    static func main() {
        let r = PlaybackCounter()
        let root = CommandLine.arguments.count > 1
            ? CommandLine.arguments[1]
            : FileManager.default.currentDirectoryPath
        let base = "Sources/MacTranslator"

        func source(_ path: String) -> String {
            (try? String(contentsOfFile: "\(root)/\(path)", encoding: .utf8)) ?? ""
        }

        let service = source("\(base)/Services/SpeechVoiceService.swift")
        let vm = source("\(base)/UI/Shared/ResultViewModel.swift")
        let view = source("\(base)/UI/Views/ResultView.swift")

        // A. Real playback state
        r.check(service.contains("@MainActor") &&
                service.contains("NSObject, ObservableObject, NSSpeechSynthesizerDelegate"),
                "P1 语音服务在主线程发布真实播放状态")
        r.check(service.contains("@Published private(set) var isSpeaking") &&
                service.contains("@Published private(set) var activeSpeechID"),
                "P2 isSpeaking / activeSpeechID 对外只读发布")
        r.check(service.contains("guard !sender.isSpeaking else { return }"),
                "P3 重启朗读时忽略上一段的过期结束回调")
        r.check(service.contains("Timer.scheduledTimer(withTimeInterval: 0.15"),
                "P4 锁屏/无音频设备时轮询兜底，图标不会卡在播放态")
        r.check(service.contains("activeSpeechID = id") && service.contains("isSpeaking = true"),
                "P5 成功后才标记播放并记录按钮 token")

        // B. Result button wiring
        r.check(vm.contains("enum SpeechPlaybackTarget") ||
                view.contains("enum SpeechPlaybackTarget"),
                "P6 原文 / 译文各有独立播放目标")
        r.check(vm.contains("speechCancellable = Publishers.CombineLatest"),
                "P7 ViewModel 跟随语音服务的实际状态")
        r.check(vm.contains("id: target?.rawValue"),
                "P8 朗读调用携带按钮 token，设置页试听不点亮结果按钮")
        r.check(vm.contains("func stopSpeechAction()") &&
                service.contains("func stop()"),
                "P9 再次点击播放图标可停止朗读")
        r.check(view.contains("speaker.wave.3.fill") &&
                view.contains("speaker.wave.2"),
                "P10 播放中切换为三道声波的喇叭图标")
        r.check(view.contains(".symbolEffect(") &&
                view.contains(".pulse.byLayer") &&
                view.contains("isActive: isActive"),
                "P11 macOS 14+ 播放时声波扩散动画")
        r.check(view.contains("scaleEffect(isActive && pulse ? 1.16 : 1)"),
                "P12 macOS 13 无 symbolEffect 时的缩放兜底")
        r.check(view.contains("speaking ? \"停止朗读"),
                "P13 播放中提示改为停止朗读")
        r.check(view.contains("speakButton(.original") &&
                view.contains("speakButton(.translated"),
                "P14 原文与译文按钮都接入播放态")

        // C. Runtime state transitions with the real synthesizer.
        let speech = SpeechVoiceService.shared
        r.check(!speech.isSpeaking && speech.activeSpeechID == nil,
                "P15 初始状态为空闲")
        let first = speech.speak("播放状态验证", family: .eddy, id: "result.original")
        r.check(first && speech.isSpeaking && speech.activeSpeechID == "result.original",
                "P16 开始朗读原文后真实状态与 token 正确")
        let second = speech.speak("playback check", family: .eddy, id: "result.translated")
        r.check(second && speech.isSpeaking && speech.activeSpeechID == "result.translated",
                "P17 切换译文后 token 被覆盖，旧按钮不再点亮")
        speech.stop()
        r.check(!speech.isSpeaking && speech.activeSpeechID == nil,
                "P18 停止后状态立即复位")

        print("SpeechPlaybackIndicatorVerification: \(r.pass)/\(r.pass + r.fail) PASS, \(r.fail) FAIL")
        if r.fail > 0 { exit(1) }
    }
}
