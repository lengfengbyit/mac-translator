import AppKit
import CoreGraphics
import SwiftUI
import Foundation

// Renders the REAL LLMInterfacesPane so the card layout can be inspected
// visually. Compile together with LLMInterfacesPane.swift + Components.swift.
// Stubs below mirror only the SettingsViewModel surface the pane consumes.

struct LLMInterface: Identifiable {
    var id: UUID
    var name: String
    var baseURL: String
    var apiKey: String?
    var model: String
    var enabled: Bool
    var priority: Int
    var supportsVision: Bool

    init(id: UUID = UUID(), name: String = "新接口", baseURL: String = "https://api.openai.com/v1",
         apiKey: String? = nil, model: String = "gpt-4o-mini", enabled: Bool = true,
         priority: Int = 1, supportsVision: Bool = false) {
        self.id = id; self.name = name; self.baseURL = baseURL; self.apiKey = apiKey
        self.model = model; self.enabled = enabled; self.priority = priority
        self.supportsVision = supportsVision
    }

    var maskedAPIKey: String {
        guard let key = apiKey, !key.isEmpty else { return "未设置" }
        if key.count <= 8 { return String(key.prefix(2)) + "••••" + String(key.suffix(2)) }
        return String(key.prefix(4)) + "••••" + String(key.suffix(4))
    }
}

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var interfaces: [LLMInterface]
    @Published var testingEndpointID: UUID?

    init(interfaces: [LLMInterface]) { self.interfaces = interfaces }

    func maskedKey(for id: UUID) -> String {
        guard let endpoint = interfaces.first(where: { $0.id == id }) else { return "未设置" }
        return endpoint.maskedAPIKey
    }
    func addInterface() { interfaces.append(LLMInterface(priority: interfaces.count + 1)) }
    func removeInterface(id: UUID) { interfaces.removeAll { $0.id == id } }
    func updateInterface(_ endpoint: LLMInterface) {
        guard let i = interfaces.firstIndex(where: { $0.id == endpoint.id }) else { return }
        interfaces[i] = endpoint
    }
    func moveInterface(id dragged: UUID, before target: UUID) {}
    func nudgeInterface(id: UUID, direction: Int) {}
    func saveAPIKey(_ key: String, for id: UUID) {
        guard let i = interfaces.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        interfaces[i].apiKey = trimmed.isEmpty ? nil : trimmed
    }
    func testInterface(_ endpoint: LLMInterface) async {}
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
struct LLMInterfacesPaneProbe {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .aqua)

        let size = NSSize(width: 780, height: 560)
        let window = NSWindow(
            contentRect: NSRect(x: 900, y: 360, width: size.width, height: size.height),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false

        let vm = SettingsViewModel(interfaces: [
            LLMInterface(name: "智谱 GLM", baseURL: "https://open.bigmodel.cn/api/paas/v4",
                         apiKey: "sk-abcdefghijklmnopqrstuvwxyz", model: "glm-4-flash",
                         priority: 1, supportsVision: false),
            LLMInterface(name: "OpenAI", baseURL: "https://api.openai.com/v1",
                         apiKey: "sk-proj-9x8y7z6w5v4u3t2s", model: "gpt-4o-mini",
                         priority: 2, supportsVision: true),
            LLMInterface(name: "本地 Ollama", baseURL: "http://localhost:11434/v1",
                         apiKey: nil, model: "qwen2.5:7b", enabled: false,
                         priority: 3, supportsVision: false)
        ])
        let hosting = NSHostingView(rootView: LLMInterfacesPane(vm: vm))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        window.contentView = hosting
        window.orderFrontRegardless()
        window.display()
        hosting.layoutSubtreeIfNeeded()
        _ = CFRunLoopRunInMode(.defaultMode, 0.6, false)
        window.display()
        hosting.layoutSubtreeIfNeeded()

        saveViewPNG(hosting, "/tmp/mt_llm_interfaces_pane.png")
        print("saved /tmp/mt_llm_interfaces_pane.png")
        window.close()
    }
}
