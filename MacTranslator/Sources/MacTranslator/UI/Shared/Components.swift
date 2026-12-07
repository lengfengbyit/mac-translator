import SwiftUI

/// Small source badge ("划词" / "OCR").
struct Badge: View {
    let text: String
    let tint: Color

    init(text: String, tint: Color = .accentColor) {
        self.text = text
        self.tint = tint
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.12))
            .clipShape(Capsule())
    }
}

/// LLM label plus optional "degraded from" hint.
struct LLMTag: View {
    let label: String
    let degradedFrom: String?

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Color.green)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.primary)
            if let degradedFrom, !degradedFrom.isEmpty {
                Text("由接口 \(degradedFrom) 降级而来")
                    .font(.system(size: 10.5))
                    .foregroundColor(.orange)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color.secondary.opacity(0.09))
        .clipShape(Capsule())
    }
}

/// Section title used by settings panes. Unified type scale: 19 / 12 / 11.5.
struct PaneHeader: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
        }
    }
}

/// Compact contextual tip. Single line, tinted surface, no heavy banner.
struct InfoBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5))
                .foregroundColor(.accentColor)
            Text(text)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.accentColor.opacity(0.10))
        .cornerRadius(8)
    }
}

/// Semantic status tones shared by every settings pane.
enum StatusTone {
    case ok, warn, off, info

    var color: Color {
        switch self {
        case .ok: return .green
        case .warn: return .orange
        case .off: return .secondary
        case .info: return .accentColor
        }
    }
}

/// Reusable status capsule. Used by LLM cards, permissions and hotkeys.
struct StatusPill: View {
    let text: String
    let tone: StatusTone

    init(_ text: String, tone: StatusTone) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(tone.color).frame(width: 5, height: 5)
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(tone.color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tone.color.opacity(0.12))
        .clipShape(Capsule())
    }
}

/// One row of permission / hotkey status, now with a semantic capsule.
struct StatusRow: View {
    let title: String
    let detail: String
    let status: String
    var statusColor: Color = .secondary
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text(status)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(statusColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(statusColor.opacity(0.12))
                .clipShape(Capsule())
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderless)
                    .font(.system(size: 10.5))
            }
        }
        .padding(.vertical, 8)
    }
}
