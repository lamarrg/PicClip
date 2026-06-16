import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack {
            Text("QuickCrop")
                .font(.largeTitle)
        }
        .frame(minWidth: 900, minHeight: 650)
    }
}
