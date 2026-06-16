import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            imageArea
        }
        .frame(minWidth: 900, minHeight: 650)
    }

    private var imageArea: some View {
        ImageDropZone()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
