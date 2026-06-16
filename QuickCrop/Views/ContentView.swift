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
        GeometryReader { geo in
            ZStack {
                if let img = model.sourceImage {
                    let imgSize = CGSize(width: img.width, height: img.height)
                    let imgRect = ViewGeometry.imageRect(forImageSize: imgSize, in: geo.size)

                    Image(img, scale: 1.0, label: Text(""))
                        .resizable()
                        .aspectRatio(contentMode: .fit)

                    CropOverlayView(cropRect: $model.cropRect, imageRect: imgRect)
                } else {
                    ImageDropZone()
                }
            }
        }
    }
}
