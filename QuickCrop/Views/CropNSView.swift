import AppKit

// AppKit view that draws a darkening overlay with a clear selection rect.
// isFlipped = true so y=0 is at top, matching image coordinate space.
// Milestone 3: draws overlay only. Mouse interaction added in Milestone 4.
final class CropNSView: NSView {

    var cropRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1) { didSet { needsDisplay = true } }
    var imageRect: CGRect = .zero                                    { didSet { needsDisplay = true } }

    // Called when user adjusts selection (wired up in Milestone 4)
    var onCropChange: ((CGRect) -> Void)?

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !imageRect.isEmpty else { return }

        let sel = ViewGeometry.cropRectToView(cropRect, imageRect: imageRect)

        // Dim outside selection
        NSColor.black.withAlphaComponent(0.45).setFill()
        let mask = NSBezierPath(rect: imageRect)
        mask.append(NSBezierPath(rect: sel))
        mask.windingRule = .evenOdd
        mask.fill()

        // White selection border
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: sel)
        border.lineWidth = 1.5
        border.stroke()
    }
}
