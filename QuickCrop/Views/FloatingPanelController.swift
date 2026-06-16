import AppKit
import SwiftUI

/// Owns the floating "Effects" panel and keeps it in sync with `AppModel.effectsDetached`.
///
/// `present` is idempotent — it builds the `NSPanel` once and reuses it. The panel's
/// close box and the in-panel "Dock" button both flip `effectsDetached` back to `false`,
/// which `ContentView` observes to call `dismiss`.
@MainActor
final class FloatingPanelController: ObservableObject {
    private var panel: NSPanel?
    private var delegate: PanelDelegate?

    func present(model: AppModel) {
        if let panel {
            panel.makeKeyAndOrderFront(nil)
            return
        }

        let content = FloatingEffectsContainer().environmentObject(model)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 360),
            styleMask: [.titled, .closable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "Effects"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentViewController = NSHostingController(rootView: content)
        panel.center()

        let delegate = PanelDelegate { [weak model] in
            model?.effectsDetached = false
        }
        panel.delegate = delegate

        self.panel = panel
        self.delegate = delegate
        panel.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        panel?.orderOut(nil)
    }
}

/// Forwards the panel's close-box click back to the model so the controls re-dock.
private final class PanelDelegate: NSObject, NSWindowDelegate {
    private let onClose: () -> Void
    init(onClose: @escaping () -> Void) { self.onClose = onClose }
    func windowWillClose(_ notification: Notification) { onClose() }
}

/// Floating-window chrome around `EffectsPanelView`: a title row with a Dock button,
/// then the vertical effect controls.
struct FloatingEffectsContainer: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Effects").font(.headline)
                Spacer()
                Button {
                    model.effectsDetached = false
                } label: {
                    Label("Dock", systemImage: "arrow.down.right.and.arrow.up.left")
                }
                .controlSize(.small)
                .help("Dock the Effects controls back into the main window")
            }
            EffectsPanelView(axis: .vertical)
        }
        .padding(16)
        .frame(minWidth: 300, alignment: .leading)
    }
}
