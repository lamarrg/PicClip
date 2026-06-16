import AppKit

// Draggable crop overlay with 8 corner/edge handles.
// isFlipped = true: y=0 at top, matching image coordinate space.
final class CropNSView: NSView {

    var cropRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1) { didSet { needsDisplay = true } }
    var imageRect: CGRect = .zero                                    { didSet { needsDisplay = true } }
    var onCropChange: ((CGRect) -> Void)?

    override var isFlipped: Bool { true }

    // MARK: - Handle geometry

    private let handleSize: CGFloat = 8

    private enum Handle: CaseIterable {
        case topLeft, top, topRight
        case left, right
        case bottomLeft, bottom, bottomRight
    }

    private func handleRect(for handle: Handle, sel: CGRect) -> CGRect {
        let s = handleSize, h = s / 2
        let origin: CGPoint
        switch handle {
        case .topLeft:     origin = CGPoint(x: sel.minX - h, y: sel.minY - h)
        case .top:         origin = CGPoint(x: sel.midX - h, y: sel.minY - h)
        case .topRight:    origin = CGPoint(x: sel.maxX - h, y: sel.minY - h)
        case .left:        origin = CGPoint(x: sel.minX - h, y: sel.midY - h)
        case .right:       origin = CGPoint(x: sel.maxX - h, y: sel.midY - h)
        case .bottomLeft:  origin = CGPoint(x: sel.minX - h, y: sel.maxY - h)
        case .bottom:      origin = CGPoint(x: sel.midX - h, y: sel.maxY - h)
        case .bottomRight: origin = CGPoint(x: sel.maxX - h, y: sel.maxY - h)
        }
        return CGRect(origin: origin, size: CGSize(width: s, height: s))
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !imageRect.isEmpty else { return }
        let sel = ViewGeometry.cropRectToView(cropRect, imageRect: imageRect)

        // Dim mask
        NSColor.black.withAlphaComponent(0.45).setFill()
        let mask = NSBezierPath(rect: imageRect)
        mask.append(NSBezierPath(rect: sel))
        mask.windingRule = .evenOdd
        mask.fill()

        // Selection border
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: sel)
        border.lineWidth = 1.5
        border.stroke()

        // Handles
        NSColor.white.setFill()
        NSColor.gray.withAlphaComponent(0.6).setStroke()
        for handle in Handle.allCases {
            let hr = handleRect(for: handle, sel: sel)
            let path = NSBezierPath(rect: hr)
            path.fill()
            path.lineWidth = 0.5
            path.stroke()
        }
    }

    // MARK: - Mouse interaction

    private var dragStart: NSPoint?
    private var dragStartCrop: CGRect?
    private var activeHandle: Handle?

    override func mouseDown(with event: NSEvent) {
        let pt  = convert(event.locationInWindow, from: nil)
        let sel = ViewGeometry.cropRectToView(cropRect, imageRect: imageRect)
        activeHandle = Handle.allCases.first { handleRect(for: $0, sel: sel).contains(pt) }
        dragStart     = pt
        dragStartCrop = cropRect
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart, let startCrop = dragStartCrop else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let dx = (pt.x - start.x) / imageRect.width
        let dy = (pt.y - start.y) / imageRect.height

        var updated: CGRect
        if let handle = activeHandle {
            updated = applied(handle: handle, dx: dx, dy: dy, to: startCrop)
        } else {
            let sel = ViewGeometry.cropRectToView(startCrop, imageRect: imageRect)
            if sel.contains(start) {
                updated = startCrop.offsetBy(dx: dx, dy: dy)
            } else {
                return
            }
        }
        cropRect = clamped(updated)
        onCropChange?(cropRect)
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil; dragStartCrop = nil; activeHandle = nil
    }

    private func applied(handle: Handle, dx: Double, dy: Double, to c: CGRect) -> CGRect {
        var x = c.minX, y = c.minY, w = c.width, h = c.height
        switch handle {
        case .topLeft:     x += dx; y += dy; w -= dx; h -= dy
        case .top:                  y += dy;           h -= dy
        case .topRight:             y += dy; w += dx;  h -= dy
        case .left:        x += dx;          w -= dx
        case .right:                         w += dx
        case .bottomLeft:  x += dx;          w -= dx;  h += dy
        case .bottom:                                   h += dy
        case .bottomRight:           w += dx;           h += dy
        }
        let minDim = 10.0 / max(imageRect.width, imageRect.height)
        w = max(w, minDim); h = max(h, minDim)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func clamped(_ r: CGRect) -> CGRect {
        let x = max(0, min(r.minX, 1 - r.width))
        let y = max(0, min(r.minY, 1 - r.height))
        let w = min(r.width,  1 - x)
        let h = min(r.height, 1 - y)
        return CGRect(x: x, y: y, width: w, height: h)
    }
}
