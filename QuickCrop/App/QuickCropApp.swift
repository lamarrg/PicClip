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
            // File ▸ Save… (⌘S) — the same export flow as the export bar's Save… button
            // (both call model.performSave). The shortcut lives HERE, not on the button, so
            // it's discoverable in the menu bar; two ⌘S claimants would race (see the ⌘V
            // lesson in known-issues.md).
            CommandGroup(replacing: .saveItem) {
                Button("Save…") { model.performSave(crop: cropState.rect) }
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(model.sourceImage == nil || model.isExporting)
            }
            // Edit ▸ Paste Image — pastes an image from the clipboard. Deliberately has NO ⌘V
            // shortcut: a second ⌘V item loses the key-equivalent race to the built-in Edit ▸ Paste,
            // and routing ⌘V through that standard command (via .onPasteCommand) didn't fire
            // reliably in this SwiftUI setup — so paste is menu-only. See known-issues.md.
            CommandGroup(after: .pasteboard) {
                Button("Paste Image") { ImageDropZone.paste(into: model) }
            }
            // View ▸ Zoom In / Zoom Out / Fit to Window (⌘+ / ⌘− / ⌘0).
            CanvasZoomCommands()
        }
    }
}

/// The standard View-menu zoom commands. The canvas zoom/pan state deliberately lives as @State
/// on ContentView (see decisions.md, 2026-06-20 zoom entry), so the menu reaches it through the
/// `canvasZoom` focused scene value that ContentView publishes; the commands disable when no
/// image is loaded, in clean-preview mode, or at a zoom limit.
struct CanvasZoomCommands: Commands {
    @FocusedValue(\.canvasZoom) private var zoom

    var body: some Commands {
        // `.toolbar` placement puts the group in the View menu — the standard home for zoom.
        CommandGroup(after: .toolbar) {
            Button("Zoom In") { zoom?.zoomIn() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(zoom?.canZoomIn != true)
            Button("Zoom Out") { zoom?.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(zoom?.canZoomOut != true)
            Button("Fit to Window") { zoom?.fit() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(zoom?.canFit != true)
        }
    }
}
