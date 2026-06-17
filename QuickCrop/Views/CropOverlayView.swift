import SwiftUI
import AppKit

struct CropOverlayView: NSViewRepresentable {
    @Binding var cropRect: CGRect
    let imageRect: CGRect
    var lockedAspect: CGFloat? = nil

    func makeNSView(context: Context) -> CropNSView {
        let view = CropNSView()
        view.imageRect = imageRect
        view.cropRect  = cropRect
        view.lockedAspect = lockedAspect
        view.onCropChange = { context.coordinator.cropRect.wrappedValue = $0 }
        view.enforceAspect()
        return view
    }

    func updateNSView(_ nsView: CropNSView, context: Context) {
        nsView.imageRect = imageRect
        nsView.cropRect  = cropRect
        nsView.lockedAspect = lockedAspect
        nsView.enforceAspect()
    }

    func makeCoordinator() -> Coordinator { Coordinator(cropRect: $cropRect) }

    final class Coordinator {
        var cropRect: Binding<CGRect>
        init(cropRect: Binding<CGRect>) { self.cropRect = cropRect }
    }
}
