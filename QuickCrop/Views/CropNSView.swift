import AppKit

// Draggable crop overlay with 8 corner/edge handles.
// isFlipped = true: y=0 at top, matching image coordinate space.
final class CropNSView: NSView {

    // Only redraw when a value actually changes — the SwiftUI round-trip re-sets cropRect to the
    // value mouseDragged already applied, so an unguarded didSet would redraw twice per drag tick.
    var cropRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1) {
        didSet { if cropRect != oldValue { needsDisplay = true } }
    }
    var imageRect: CGRect = .zero {
        didSet { if imageRect != oldValue { needsDisplay = true } }
    }
    var lockedAspect: CGFloat? {
        didSet { if lockedAspect != oldValue { needsDisplay = true } }
    }
    var rotationActive: Bool = false
    // Source image dimensions in pixels — used only to describe the selection to accessibility
    // clients (VoiceOver) in real output pixels. Not part of any geometry math.
    var sourcePixelSize: CGSize = .zero
    var onCropChange: ((CGRect) -> Void)?
    // Fired true on mouseDown / false on mouseUp so the live size readout can drop its
    // NSTextField-backed editable fields for a cheap `Text` during the drag.
    var onDragStateChange: ((Bool) -> Void)?
    // Zoom: scroll/pinch reports a zoom factor + the cursor anchor (view coords). Pan: ⌥-drag
    // reports an incremental delta (view points). ContentView applies both (clamped).
    var onZoom: ((CGFloat, CGPoint) -> Void)?
    var onPan: ((CGSize) -> Void)?

    private var enforcedAspect: CGFloat?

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
        // Position each handle fully INSIDE the selection — flush to its edge/corner, not
        // straddling the border. A straddling handle's outer half falls outside the clickable
        // view when the selection is at the image edge (e.g. a full-frame crop), so only its
        // inner half was grabbable. Insetting keeps the whole handle grabbable everywhere.
        // (Edge handles stay centered along their parallel axis; corner handles tuck into the
        // corner.) This rect is drawn as-is; hit-testing inflates it (see mouseDown), so the
        // visual and the grab zone stay centered on the same spot.
        let leftX = sel.minX, midX = sel.midX - h, rightX  = sel.maxX - s
        let topY  = sel.minY, midY = sel.midY - h, bottomY = sel.maxY - s
        let origin: CGPoint
        switch handle {
        case .topLeft:     origin = CGPoint(x: leftX,  y: topY)
        case .top:         origin = CGPoint(x: midX,   y: topY)
        case .topRight:    origin = CGPoint(x: rightX, y: topY)
        case .left:        origin = CGPoint(x: leftX,  y: midY)
        case .right:       origin = CGPoint(x: rightX, y: midY)
        case .bottomLeft:  origin = CGPoint(x: leftX,  y: bottomY)
        case .bottom:      origin = CGPoint(x: midX,   y: bottomY)
        case .bottomRight: origin = CGPoint(x: rightX, y: bottomY)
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

        // Selection border — dual-tone (a dark halo under the white line) so it stays visible
        // over any image content; a lone white border disappears on light photos.
        NSColor.black.withAlphaComponent(0.55).setStroke()
        let halo = NSBezierPath(rect: sel)
        halo.lineWidth = 3.5
        halo.stroke()
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: sel)
        border.lineWidth = 1.5
        border.stroke()

        // Handles — white fill with a solid dark outline (the old 0.5pt 60%-gray hairline was
        // near-invisible on light images, and the handles sit INSIDE the undimmed selection).
        NSColor.white.setFill()
        NSColor.black.withAlphaComponent(0.55).setStroke()
        for handle in Handle.allCases {
            let hr = handleRect(for: handle, sel: sel)
            let path = NSBezierPath(rect: hr)
            path.fill()
            path.lineWidth = 1
            path.stroke()
        }
    }

    // MARK: - Mouse interaction

    private var dragStart: NSPoint?
    private var dragStartCrop: CGRect?
    private var activeHandle: Handle?
    private var panning = false
    private var panLast: NSPoint?
    // Tracks whether onDragStateChange(true) has already fired for the current gesture, so the
    // readout swaps to a cheap `Text` exactly once per drag (on the first move that actually
    // changes the crop) rather than on every plain click.
    private var dragStateNotified = false

    override func mouseDown(with event: NSEvent) {
        // Clicking the canvas gives it keyboard focus, so arrow-key crop nudging works right away.
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        // ⌥-drag pans the (zoomed) image instead of editing the crop selection.
        if event.modifierFlags.contains(.option) {
            panning = true
            panLast = pt
            return
        }
        let sel = ViewGeometry.cropRectToView(cropRect, imageRect: imageRect)
        // Handles hit-test against a 24×24pt zone (the 8×8 visual inflated by 8 per side) —
        // meets the WCAG minimum target size, and stops a near-miss on a handle from becoming
        // a destructive selection *move*. Drawing still uses the un-inflated rect.
        activeHandle = Handle.allCases.first {
            handleRect(for: $0, sel: sel).insetBy(dx: -8, dy: -8).contains(pt)
        }
        dragStart     = pt
        dragStartCrop = cropRect
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if panning {
            if let last = panLast {
                onPan?(CGSize(width: pt.x - last.x, height: pt.y - last.y))
            }
            panLast = pt
            return
        }
        guard let start = dragStart, let startCrop = dragStartCrop else { return }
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
        if !dragStateNotified {
            dragStateNotified = true
            onDragStateChange?(true)   // first real move: swap readout to a cheap Text
        }
        onCropChange?(cropRect)
    }

    override func mouseUp(with event: NSEvent) {
        panning = false; panLast = nil
        dragStart = nil; dragStartCrop = nil; activeHandle = nil
        if dragStateNotified {
            dragStateNotified = false
            onDragStateChange?(false)   // drag ended: restore the editable size fields
        }
    }

    // Plain two-finger scroll PANS the (zoomed) image; ⌘+scroll zooms (cursor-anchored). Pinch
    // also zooms. ContentView owns the zoom/pan state and clamps. See ViewGeometry helpers.
    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            guard event.scrollingDeltaY != 0 else { return }
            let factor = exp(event.scrollingDeltaY * 0.01)   // ⌘+scroll up = zoom in (tunable)
            onZoom?(factor, convert(event.locationInWindow, from: nil))
        } else {
            guard event.scrollingDeltaX != 0 || event.scrollingDeltaY != 0 else { return }
            // Content follows the fingers, like a scroll view (sign tunable).
            onPan?(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
        }
    }

    override func magnify(with event: NSEvent) {
        guard event.magnification != 0 else { return }
        onZoom?(1 + event.magnification, convert(event.locationInWindow, from: nil))
    }

    // MARK: - Keyboard interaction
    //
    // The crop selection is fully keyboard-operable: arrow keys move it, Shift+arrows resize it
    // (driving the bottom-right handle through the same math as a mouse drag, so min-size,
    // bounds, and the aspect lock all hold), and Option makes either step 10×. The view takes
    // focus on click, and via Tab with Full Keyboard Access; the standard focus ring shows when
    // it has keyboard focus.

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { bounds.fill() }

    override func keyDown(with event: NSEvent) {
        guard !imageRect.isEmpty else { super.keyDown(with: event); return }
        let big = event.modifierFlags.contains(.option)
        let stepX = (big ? 10.0 : 1.0) / imageRect.width    // 1 canvas point per press, 10 with ⌥
        let stepY = (big ? 10.0 : 1.0) / imageRect.height

        var dx = 0.0, dy = 0.0
        switch event.specialKey {
        case .leftArrow?:  dx = -stepX
        case .rightArrow?: dx = stepX
        case .upArrow?:    dy = -stepY
        case .downArrow?:  dy = stepY
        default:
            super.keyDown(with: event)
            return
        }

        let updated: CGRect
        if event.modifierFlags.contains(.shift) {
            updated = applied(handle: .bottomRight, dx: dx, dy: dy, to: cropRect)
        } else {
            updated = cropRect.offsetBy(dx: dx, dy: dy)
        }
        cropRect = clamped(updated)
        onCropChange?(cropRect)
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    // MARK: - Accessibility
    //
    // A bare NSView exposes nothing — without these overrides the entire editing canvas (the
    // app's core interaction) is invisible to VoiceOver.

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityRoleDescription() -> String? { "crop selection" }
    override func accessibilityLabel() -> String? { "Crop selection" }

    override func accessibilityValue() -> Any? {
        guard sourcePixelSize.width > 0, sourcePixelSize.height > 0 else { return nil }
        let w = Int((cropRect.width  * sourcePixelSize.width).rounded())
        let h = Int((cropRect.height * sourcePixelSize.height).rounded())
        let x = Int((cropRect.minX   * sourcePixelSize.width).rounded())
        let y = Int((cropRect.minY   * sourcePixelSize.height).rounded())
        return "\(w) by \(h) pixels, from \(x), \(y)"
    }

    override func accessibilityHelp() -> String? {
        "Arrow keys move the selection, Shift-arrows resize it; hold Option for larger steps"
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

        guard let ratio = lockedAspect, imageRect.width > 0, imageRect.height > 0 else {
            return CGRect(x: x, y: y, width: w, height: h)
        }
        return aspectConstrained(handle: handle, width: w, height: h,
                                 ratio: ratio, minDim: minDim, start: c)
    }

    /// A resize result constrained to the locked pixel aspect ratio, anchored to the
    /// stationary corner/edge of the drag's start rect so the handle you grabbed is the
    /// one that moves.
    private func aspectConstrained(handle: Handle, width w: CGFloat, height h: CGFloat,
                                   ratio: CGFloat, minDim: CGFloat, start c: CGRect) -> CGRect {
        let k = ViewGeometry.normalizedWidthPerHeight(forAspect: ratio, imageRect: imageRect)

        var nw = w, nh = h
        switch handle {
        case .left, .right:
            nh = w / k                                  // width drives the height
        case .top, .bottom:
            nw = h * k                                  // height drives the width
        case .topLeft, .topRight, .bottomLeft, .bottomRight:
            // Follow the furthest drag: pick whichever axis yields the larger selection.
            if w * (w / k) >= (h * k) * h { nh = w / k } else { nw = h * k }
        }
        // Hold the ratio while honoring the minimum size and the image bounds.
        if nw < minDim { nw = minDim; nh = nw / k }
        if nh < minDim { nh = minDim; nw = k * nh }
        if nw > 1 { nw = 1; nh = nw / k }
        if nh > 1 { nh = 1; nw = k * nh }

        let x: CGFloat, y: CGFloat
        switch handle {
        case .bottomRight: x = c.minX;          y = c.minY
        case .topLeft:     x = c.maxX - nw;     y = c.maxY - nh
        case .topRight:    x = c.minX;          y = c.maxY - nh
        case .bottomLeft:  x = c.maxX - nw;     y = c.minY
        case .right:       x = c.minX;          y = c.midY - nh / 2
        case .left:        x = c.maxX - nw;     y = c.midY - nh / 2
        case .bottom:      x = c.midX - nw / 2; y = c.minY
        case .top:         x = c.midX - nw / 2; y = c.maxY - nh
        }
        return CGRect(x: x, y: y, width: nw, height: nh)
    }

    /// Hold the selection to the locked ratio. Snaps when the lock/ratio changes, when a fresh
    /// full-frame selection appears (e.g. after loading an image), or whenever the selection has
    /// drifted off the locked ratio — so the output always matches the lock. Deliberately skips
    /// the drift re-snap while a rotation is applied, where the target ratio `k` shifts every
    /// frame and re-snapping would make the selection jitter. See known-issues.md.
    func enforceAspect() {
        guard let ratio = lockedAspect, imageRect.width > 0, imageRect.height > 0,
              cropRect.height > 0 else {
            enforcedAspect = nil
            return
        }
        let k = ViewGeometry.normalizedWidthPerHeight(forAspect: ratio, imageRect: imageRect)
        let offRatio    = abs(cropRect.width / cropRect.height - k) >= 0.001
        let lockChanged = enforcedAspect != ratio
        let isFreshFull = abs(cropRect.width - 1) < 0.0001 && abs(cropRect.height - 1) < 0.0001
        enforcedAspect  = ratio

        guard offRatio, lockChanged || isFreshFull || !rotationActive else { return }
        let snapped = ViewGeometry.snap(cropRect, toAspect: ratio, imageRect: imageRect)
        cropRect = snapped
        DispatchQueue.main.async { [weak self] in self?.onCropChange?(snapped) }
    }

    private func clamped(_ r: CGRect) -> CGRect {
        let x = max(0, min(r.minX, 1 - r.width))
        let y = max(0, min(r.minY, 1 - r.height))
        let w = min(r.width,  1 - x)
        let h = min(r.height, 1 - y)
        return CGRect(x: x, y: y, width: w, height: h)
    }
}
