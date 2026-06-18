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
