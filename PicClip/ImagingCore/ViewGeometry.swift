import CoreGraphics

// Pure geometry helpers — no UI imports.
enum ViewGeometry {

    /// Returns the rect (in view coordinates, origin top-left) where an image
    /// with `imageSize` is displayed inside a view of `viewSize` using .fit scaling.
    static func imageRect(forImageSize imageSize: CGSize, in viewSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              viewSize.width > 0, viewSize.height > 0 else { return .zero }

        let imageAspect = imageSize.width / imageSize.height
        let viewAspect  = viewSize.width  / viewSize.height

        let scale: CGFloat
        let offsetX: CGFloat
        let offsetY: CGFloat

        if imageAspect > viewAspect {
            // Image wider than view — letterbox top/bottom
            scale   = viewSize.width / imageSize.width
            offsetX = 0
            offsetY = (viewSize.height - imageSize.height * scale) / 2
        } else {
            // Image taller than view — pillarbox left/right
            scale   = viewSize.height / imageSize.height
            offsetX = (viewSize.width - imageSize.width * scale) / 2
            offsetY = 0
        }

        return CGRect(
            x: offsetX, y: offsetY,
            width:  imageSize.width  * scale,
            height: imageSize.height * scale
        )
    }

    /// Convert a normalized crop rect (0...1, top-left origin) to view coordinates.
    static func cropRectToView(_ normalized: CGRect, imageRect: CGRect) -> CGRect {
        CGRect(
            x: imageRect.minX + normalized.minX * imageRect.width,
            y: imageRect.minY + normalized.minY * imageRect.height,
            width:  normalized.width  * imageRect.width,
            height: normalized.height * imageRect.height
        )
    }

    /// Convert a view-space rect to a normalized crop rect (0...1).
    static func viewRectToCrop(_ viewRect: CGRect, imageRect: CGRect) -> CGRect {
        guard imageRect.width > 0, imageRect.height > 0 else {
            return CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        return CGRect(
            x: (viewRect.minX - imageRect.minX) / imageRect.width,
            y: (viewRect.minY - imageRect.minY) / imageRect.height,
            width:  viewRect.width  / imageRect.width,
            height: viewRect.height / imageRect.height
        )
    }

    // MARK: - Zoom & pan

    /// The on-screen rect for a zoomed/panned image. `fit` is the base `.fit` rect (from
    /// `imageRect`); the result scales it about the canvas center by `zoom` and applies `pan`
    /// (canvas points), with pan clamped so the image never reveals empty space beyond its size
    /// — locked to centered on any axis where the scaled image is no larger than the canvas.
    /// At `zoom == 1`, `pan == .zero` this returns `fit` unchanged.
    static func zoomedImageRect(fit: CGRect, canvasSize: CGSize, zoom: CGFloat, pan: CGSize) -> CGRect {
        let w = fit.width  * zoom
        let h = fit.height * zoom
        let p = clampPan(pan, fit: fit, canvasSize: canvasSize, zoom: zoom)
        let x = (canvasSize.width  - w) / 2 + p.width
        let y = (canvasSize.height - h) / 2 + p.height
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Clamp a pan offset to the limits implied by a zoomed image in a canvas: you can pan until
    /// an image edge meets the canvas edge, and no further (and not at all on an axis where the
    /// scaled image fits within the canvas).
    static func clampPan(_ pan: CGSize, fit: CGRect, canvasSize: CGSize, zoom: CGFloat) -> CGSize {
        let limitX = max(0, (fit.width  * zoom - canvasSize.width)  / 2)
        let limitY = max(0, (fit.height * zoom - canvasSize.height) / 2)
        return CGSize(width:  min(max(pan.width,  -limitX), limitX),
                      height: min(max(pan.height, -limitY), limitY))
    }

    /// The pan that keeps the canvas point `anchor` over the same image location when zoom changes
    /// from `oldZoom` to `newZoom` (cursor-anchored zoom). Result is clamped via `clampPan`.
    static func panForAnchoredZoom(anchor: CGPoint, canvasSize: CGSize, fit: CGRect,
                                   oldZoom: CGFloat, newZoom: CGFloat, oldPan: CGSize) -> CGSize {
        let old = zoomedImageRect(fit: fit, canvasSize: canvasSize, zoom: oldZoom, pan: oldPan)
        guard old.width > 0, old.height > 0 else { return oldPan }
        let u = (anchor.x - old.minX) / old.width   // anchor as a fraction of the image
        let v = (anchor.y - old.minY) / old.height
        let newW = fit.width  * newZoom
        let newH = fit.height * newZoom
        // Want: newOrigin + (u,v)·newSize == anchor; and origin = (canvas - size)/2 + pan.
        let panX = (anchor.x - u * newW) - (canvasSize.width  - newW) / 2
        let panY = (anchor.y - v * newH) - (canvasSize.height - newH) / 2
        return clampPan(CGSize(width: panX, height: panY), fit: fit, canvasSize: canvasSize, zoom: newZoom)
    }

    // MARK: - Output size

    /// The exact integer output pixel size for a normalized crop of a source image at a uniform
    /// scale. The on-screen size readout and the export pipeline both go through this, so the
    /// saved file's dimensions match what the readout shows (and a locked ratio stays exact).
    static func outputPixelSize(sourceWidth: Int, sourceHeight: Int,
                                crop: CGRect, scale: Double) -> (width: Int, height: Int) {
        let w = Double(sourceWidth)  * Double(crop.width)  * scale
        let h = Double(sourceHeight) * Double(crop.height) * scale
        return (max(1, Int(w.rounded())), max(1, Int(h.rounded())))
    }

    // MARK: - Aspect-ratio locking

    /// Normalized width-per-unit-height for a target pixel aspect ratio (W:H) on an image
    /// displayed in `imageRect`. With this `k`, a normalized rect of width `k*h` and height
    /// `h` has an on-screen / output proportion of exactly `ratio`. The conversion goes
    /// through the image's pixel aspect because the crop rect is normalized to the image.
    static func normalizedWidthPerHeight(forAspect ratio: CGFloat, imageRect: CGRect) -> CGFloat {
        guard imageRect.width > 0, imageRect.height > 0, ratio > 0 else { return 1 }
        return ratio * imageRect.height / imageRect.width
    }

    /// Reshape a normalized crop rect to the target pixel aspect ratio (W:H), keeping its
    /// center, shrinking the longer side so it never grows past the image, clamped to 0...1.
    static func snap(_ crop: CGRect, toAspect ratio: CGFloat, imageRect: CGRect) -> CGRect {
        let k = normalizedWidthPerHeight(forAspect: ratio, imageRect: imageRect)
        guard k > 0 else { return crop }

        var w = crop.width
        var h = crop.height
        if w > k * h {
            w = k * h          // too wide — shrink width to match ratio
        } else {
            h = w / k          // too tall — shrink height to match ratio
        }
        // Never exceed the image bounds.
        if w > 1 { w = 1; h = w / k }
        if h > 1 { h = 1; w = k * h }

        var x = crop.midX - w / 2
        var y = crop.midY - h / 2
        x = max(0, min(x, 1 - w))
        y = max(0, min(y, 1 - h))
        return CGRect(x: x, y: y, width: w, height: h)
    }
}
