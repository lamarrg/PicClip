import SwiftUI
import AppKit

struct CropOverlayView: NSViewRepresentable {
    @Binding var cropRect: CGRect
    let imageRect: CGRect
    var lockedAspect: CGFloat? = nil
    // When a rotation is applied the display image's aspect (and thus the normalized target
    // ratio `k`) shifts, so re-snapping a locked selection would make it jitter. Passed through
    // so enforceAspect skips the drift re-snap while rotating. See known-issues.md.
    var rotationActive: Bool = false

    func makeNSView(context: Context) -> CropNSView {
        let view = CropNSView()
        view.imageRect = imageRect
        view.cropRect  = cropRect
        view.lockedAspect = lockedAspect
        view.rotationActive = rotationActive
        view.onCropChange = { context.coordinator.cropRect.wrappedValue = $0 }
        view.enforceAspect()
        return view
    }

    func updateNSView(_ nsView: CropNSView, context: Context) {
        nsView.imageRect = imageRect
        nsView.cropRect  = cropRect
        nsView.lockedAspect = lockedAspect
        nsView.rotationActive = rotationActive
        nsView.enforceAspect()
    }

    func makeCoordinator() -> Coordinator { Coordinator(cropRect: $cropRect) }

    final class Coordinator {
        var cropRect: Binding<CGRect>
        init(cropRect: Binding<CGRect>) { self.cropRect = cropRect }
    }
}
