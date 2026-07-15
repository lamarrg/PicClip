import SwiftUI
import AppKit

struct CropOverlayView: NSViewRepresentable {
    @Binding var cropRect: CGRect
    let imageRect: CGRect
    // Source image dimensions in pixels — lets the NSView describe the selection to VoiceOver
    // in real output pixels. Display/crop math is unaffected.
    var sourcePixelSize: CGSize = .zero
    var lockedAspect: CGFloat? = nil
    // When a rotation is applied the display image's aspect (and thus the normalized target
    // ratio `k`) shifts, so re-snapping a locked selection would make it jitter. Passed through
    // so enforceAspect skips the drift re-snap while rotating. See known-issues.md.
    var rotationActive: Bool = false
    // Called true while the user actively drags the selection, false when the drag ends, so the
    // live size readout can use a cheap `Text` during the drag instead of editable TextFields.
    var onDragStateChange: ((Bool) -> Void)? = nil
    // Zoom/pan input from the canvas: scroll/pinch reports (zoom factor, cursor anchor); ⌥-drag
    // reports an incremental pan delta. ContentView owns the zoom/pan state and applies these.
    var onZoom: ((CGFloat, CGPoint) -> Void)? = nil
    var onPan: ((CGSize) -> Void)? = nil

    func makeNSView(context: Context) -> CropNSView {
        let view = CropNSView()
        view.imageRect = imageRect
        view.cropRect  = cropRect
        view.sourcePixelSize = sourcePixelSize
        view.lockedAspect = lockedAspect
        view.rotationActive = rotationActive
        view.onCropChange = { context.coordinator.cropRect.wrappedValue = $0 }
        view.onDragStateChange = { context.coordinator.onDragStateChange?($0) }
        view.onZoom = onZoom
        view.onPan  = onPan
        view.enforceAspect()
        return view
    }

    func updateNSView(_ nsView: CropNSView, context: Context) {
        context.coordinator.onDragStateChange = onDragStateChange
        nsView.imageRect = imageRect
        nsView.cropRect  = cropRect
        nsView.sourcePixelSize = sourcePixelSize
        nsView.lockedAspect = lockedAspect
        nsView.rotationActive = rotationActive
        nsView.onZoom = onZoom
        nsView.onPan  = onPan
        nsView.enforceAspect()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(cropRect: $cropRect, onDragStateChange: onDragStateChange)
    }

    final class Coordinator {
        var cropRect: Binding<CGRect>
        var onDragStateChange: ((Bool) -> Void)?
        init(cropRect: Binding<CGRect>, onDragStateChange: ((Bool) -> Void)?) {
            self.cropRect = cropRect
            self.onDragStateChange = onDragStateChange
        }
    }
}
