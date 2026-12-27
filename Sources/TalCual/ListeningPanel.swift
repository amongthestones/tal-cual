import AppKit
import SwiftUI

/// A small panel at the bottom of the screen while Tal Cual listens. It never
/// takes the keyboard or the mouse, so the text still lands where the cursor is.
@MainActor
final class ListeningPanelController {
    private let dictation: Dictation
    private var panel: NSPanel?

    init(dictation: Dictation) {
        self.dictation = dictation
    }

    func update() {
        switch dictation.state {
        case .listening where dictation.showPanel: show()
        // Already up from listening: keep it until the text is pasted.
        case .transcribing: break
        default:
            panel?.orderOut(nil)
            panel = nil
        }
    }

    private func show() {
        guard panel == nil else { return }
        let size = NSSize(width: 460, height: 90)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        let content = NSHostingView(rootView: ListeningView(dictation: dictation).frame(width: size.width, height: size.height))
        content.sizingOptions = []
        panel.contentView = content
        // The screen with the window you're typing in.
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.minY + 12))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }
}

private struct ListeningView: View {
    let dictation: Dictation
    @State private var levels = [Float](repeating: 0, count: 24)
    @State private var loudest: Float = 0
    @State private var started = Date()

    /// A working microphone picks up some noise even in a quiet room (about
    /// 0.0001). Zero means it's muted, or the MacBook's lid is closed.
    private var silent: Bool { loudest < 0.000_001 && Date().timeIntervalSince(started) > 1.5 }

    var body: some View {
        HStack(spacing: 12) {
            if dictation.state == .transcribing {
                ProgressView().controlSize(.small)
                Text("Writing…")
            } else if silent {
                Image(systemName: "mic.slash.fill").foregroundStyle(.red)
                Text("No sound from the microphone")
            } else {
                HStack(spacing: 3) {
                    ForEach(levels.indices, id: \.self) { index in
                        Capsule().frame(width: 3, height: 4 + 22 * barHeight(levels[index]))
                    }
                }
                .foregroundStyle(.red)
                .frame(height: 26)
                .accessibilityHidden(true)
                if let hint { hint.foregroundStyle(.secondary) }
            }
        }
        .font(.callout)
        .lineLimit(1)
        .padding(.horizontal, 18)
        .frame(height: 44)
        .modifier(PanelBackground())
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                guard case .listening = dictation.state else { continue }
                let level = dictation.level
                loudest = max(loudest, level)
                levels.removeFirst()
                levels.append(level)
            }
        }
    }

    /// Decibels, so quiet and loud voices both move the bars: -65 dB is flat, -15 dB is full.
    private func barHeight(_ level: Float) -> CGFloat {
        CGFloat(min(1, max(0, (20 * log10(max(level, 0.000_001)) + 65) / 50)))
    }

    private var hint: Text? {
        guard case .listening(let handsFree, let galician) = dictation.state else { return nil }
        if dictation.makingNote, handsFree {
            return Text("New note · \(dictation.key.prefix)\(Image(systemName: dictation.key.symbolName)) to finish, Esc to cancel")
        }
        let parts = [dictation.makingNote ? "New note" : nil, galician ? "Galician" : nil, handsFree ? "Esc to cancel" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : Text(parts.joined(separator: " · "))
    }
}

private struct PanelBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(.regularMaterial, in: .capsule)
        }
    }
}
