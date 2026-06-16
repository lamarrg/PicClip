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
}
