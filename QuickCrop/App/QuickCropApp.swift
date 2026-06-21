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
            // Edit ▸ Paste Image (⌘V). Sits after the standard pasteboard items; a focused text
            // field's field editor handles ⌘V first (via the window's performKeyEquivalent), so
            // this only fires when no text field is focused — i.e. paste an image onto the canvas.
            CommandGroup(after: .pasteboard) {
                Button("Paste Image") { ImageDropZone.paste(into: model) }
                    .keyboardShortcut("v", modifiers: .command)
            }
        }
    }
}
