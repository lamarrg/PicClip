import SwiftUI
import AppKit

struct CropOverlayView: NSViewRepresentable {
    @Binding var cropRect: CGRect
    let imageRect: CGRect

    func makeNSView(context: Context) -> CropNSView {
        let view = CropNSView()
        view.cropRect  = cropRect
        view.imageRect = imageRect
        view.onCropChange = { context.coordinator.cropRect.wrappedValue = $0 }
        return view
    }

    func updateNSView(_ nsView: CropNSView, context: Context) {
        nsView.cropRect  = cropRect
        nsView.imageRect = imageRect
    }

    func makeCoordinator() -> Coordinator { Coordinator(cropRect: $cropRect) }

    final class Coordinator {
        var cropRect: Binding<CGRect>
        init(cropRect: Binding<CGRect>) { self.cropRect = cropRect }
    }
}
