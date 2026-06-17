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
    }
}
