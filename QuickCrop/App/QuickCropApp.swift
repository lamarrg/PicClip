import SwiftUI

@main
struct QuickCropApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var cropState = CropState()

    var body: some Scene {
        WindowGroup {
            ContentView()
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
        }
    }
}
