import AppKit
import CoreGraphics
import SwiftUI
import Foundation

// Renders the real OCR / Permission / Hotkey panes side by side so the B-tier
// visual unification can be inspected. Compile together with Components.swift
// and the three pane files. Stubs mirror only the surface the panes consume.

enum OCRMode: String, Codable, CaseIterable, Identifiable {
    case localVision, multimodalLLM
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .localVision: return "本地 Vision 优先"
        case .multimodalLLM: return "多模态 LLM 优先"
        }
    }
}

enum PermissionType: String, Codable, CaseIterable, Identifiable {
    case accessibility, screenRecording, automation
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .accessibility: return "辅助功能"
        case .screenRecording: return "屏幕录制"
        case .automation: return "自动化"
        }
    }
    var purpose: String {
        switch self {
        case .accessibility: return "读取选中文本（AXUIElement）与模拟 ⌘C 兜底"
        case .screenRecording: return "区域截图与 OCR 识别必需"
        case .automation: return "从浏览器读取选中文字（可选）"
        }
    }
}

struct PermissionState {
    let displayText: String
    let isGranted: Bool
    static let unknown = PermissionState(displayText: "◌ 需确认", isGranted: false)
}

struct HotkeyBinding: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var displayString: String {
        switch (keyCode, modifiers) {
        case (2, 2048): return "⌥ D"
        case (1, _): return "⌥⇧ S"
        case (34, _): return "⌥⇧ I"
        default: return "⌥ ?"
        }
    }
    static let selectionDefault = HotkeyBinding(keyCode: 2, modifiers: 2048)
    static let ocrDefault = HotkeyBinding(keyCode: 1, modifiers: 2048 | 512)
    static let inputDefault = HotkeyBinding(keyCode: 34, modifiers: 2048 | 512)
}

enum HotkeyTarget: String {
    case selection, ocr, input
}

struct HotkeyBindings {
    var selection = HotkeyBinding.selectionDefault
    var ocr = HotkeyBinding.ocrDefault
    var input = HotkeyBinding.inputDefault
}

struct AppSettings {
    var ocrMode: OCRMode = .localVision
    var hotkeys = HotkeyBindings()
    var speechVoiceFamily: String = "eddy"
    var resultOpacity: Double = 1.0
    var targetLanguageMode: Int = 0
    var targetLanguage: String = "简体中文"
    var sourceAutoDetect: Bool = true
    var sourceLanguage: String = "auto"
    var cacheEnabled: Bool = true
}

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var settings = AppSettings()
    @Published var permissionStates: [PermissionType: PermissionState] = [
        .accessibility: PermissionState(displayText: "✓ 已授权", isGranted: true),
        .screenRecording: PermissionState(displayText: "◌ 需确认", isGranted: false),
        .automation: PermissionState(displayText: "✓ 已授权", isGranted: true)
    ]
    @Published var hotkeyConflict: String? = nil

    func setOCRMode(_ mode: OCRMode) { settings.ocrMode = mode }
    func openPermissionSettings(_ type: PermissionType) {}
    func refreshPermissions() {}
    func updateHotkey(_ binding: HotkeyBinding, for type: HotkeyTarget) {}
}

private func saveViewPNG(_ view: NSView, _ path: String) {
    let bounds = view.bounds
    let scale: CGFloat = 2
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(bounds.width * scale),
        pixelsHigh: Int(bounds.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { return }
    rep.size = bounds.size
    if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    view.cacheDisplay(in: bounds, to: rep)
    if let data = rep.representation(using: .png, properties: [:]) {
        try? data.write(to: URL(fileURLWithPath: path))
    }
}

@main
struct SettingsPanesProbe {
    static func main() {
        let vm = SettingsViewModel()
        let panes: [(String, AnyView)] = [
            ("ocr", AnyView(OCRPane(vm: vm))),
            ("permission", AnyView(PermissionPane(vm: vm))),
            ("hotkey", AnyView(HotkeyPane(vm: vm)))
        ]
        for (name, pane) in panes {
            let hosting = NSHostingView(rootView: pane)
            hosting.frame = NSRect(x: 0, y: 0, width: 610, height: 520)
            hosting.layoutSubtreeIfNeeded()
            let path = "/tmp/mt_ui_b_\(name).png"
            saveViewPNG(hosting, path)
            print("saved \(path)")
        }
    }
}
