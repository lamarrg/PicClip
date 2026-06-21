import SwiftUI

@main
struct QuickCropApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var cropState = CropState()

    var body: some Scene {
        WindowGroup {
            // cropState is passed to ContentView as a plain value (so ContentView doesn't
            // re-render on every crop-drag tick) AND injected into the environment for the small
            // subviews that DO need to observe it live (OutputSizeFields, QualityPreviewImage).
            ContentView(cropState: cropState)
                .environmentObject(model)
                .environmentObject(cropState)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            // Standard File ▸ Open (⌘O) so a new image can always be loaded — including
            // replacing one that's already open (the in-canvas drop zone is only shown
            // before the first image).
            CommandGroup(replacing: .newItem) {
                Button("Open Image…") { ImageDropZone.openPanel(into: model) }
                    .keyboardShortcut("o", modifiers: .command)
            }
            // Edit ▸ Paste Image — pastes an image from the clipboard. Deliberately has NO ⌘V
            // shortcut: a second ⌘V item loses the key-equivalent race to the built-in Edit ▸ Paste,
            // and routing ⌘V through that standard command (via .onPasteCommand) didn't fire
            // reliably in this SwiftUI setup — so paste is menu-only. See known-issues.md.
            CommandGroup(after: .pasteboard) {
                Button("Paste Image") { ImageDropZone.paste(into: model) }
            }
        }
    }
}
