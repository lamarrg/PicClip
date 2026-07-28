import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    // Held WITHOUT observation (plain `let`, not @EnvironmentObject) so a crop-selection drag —
    // which republishes `cropState` dozens of times/sec — does NOT re-run ContentView.body (its
    // GeometryReader + ViewThatFits toolbar re-evaluation cost ~260ms/move = the stutter). The
    // overlay updates itself natively during a drag; only the small `OutputSizeFields` subview
    // observes cropState to keep the live px readout updating.
    let cropState: CropState
    @State private var isDropTargeted = false
    // The window's undo manager — handed to the model so replacing an image (the one
    // destructive, session-wiping action) registers an undo. See AppModel's undo section.
    @Environment(\.undoManager) private var undoManager

    // View-only zoom of the working canvas (separate from the output Scale). 1.0 = fit-to-canvas.
    // `pan` is the canvas-point offset of the zoomed image, clamped so it can't reveal empty
    // space. Both are plain @State here: they change on deliberate zoom/pan input (not per crop
    // tick), so re-rendering ContentView for them is fine; a crop drag still doesn't touch them.
    @State private var zoom: CGFloat = 1.0
    @State private var pan: CGSize = .zero
    private static let minZoom: CGFloat = 1.0
    private static let maxZoom: CGFloat = 8.0
    private static let zoomStep: CGFloat = 1.4   // ± button multiplier

    /// A binding to the crop rect built by hand (cropState isn't observed here, so `$cropState`
    /// isn't available). Reads/writes pass straight through to the shared object.
    private var cropBinding: Binding<CGRect> {
        Binding(get: { cropState.rect }, set: { cropState.rect = $0 })
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.sourceImage != nil {
                ToolbarView()
                Divider()
            }
            imageArea
            if model.sourceImage != nil {
                Divider()
                scaleBar
                Divider()
                // cropState is passed as a plain value (not observed) so the export bar
                // doesn't re-render while the crop is being dragged.
                ExportPanel(cropState: cropState)
            }
        }
        .frame(minWidth: 900, minHeight: 650)
        .onAppear {
            // Wire the model's undo support: the window's UndoManager and a reader for the
            // live crop rect (which lives in CropState, out of the model's reach).
            model.undoManager = undoManager
            model.currentCropRect = { cropState.rect }
        }
        .onChange(of: model.imageGeneration) { _ in
            model.undoManager = undoManager   // keep fresh across window lifecycle; cheap
            // A fresh load resets to the full frame; an undo restore carries the prior
            // selection in via pendingCropRect.
            cropState.rect = model.pendingCropRect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            model.pendingCropRect = nil
            zoom = 1; pan = .zero
        }
    }

    // MARK: - Scale bar

    private var scaleBar: some View {
        HStack(spacing: 12) {
            Text("Scale")
                .foregroundStyle(.secondary)
                .font(.caption)
            Slider(value: $model.scaleFactor, in: 0.1...4.0)
                .frame(width: 160)
                .accessibilityLabel("Scale")
            Text("\(Int(model.scaleFactor * 100))%")
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
            if model.sourceImage != nil {
                Divider().frame(height: 16)
                // The live output-size fields are their own view so they (and only they) re-render
                // on a crop drag — not the whole ContentView.
                OutputSizeFields()
            }
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Image area

    private var imageArea: some View {
        GeometryReader { geo in
            // The processed image's fit rect, then the zoomed/panned rect both the image and the
            // crop overlay are placed at. Feeding the overlay the same (zoomed) imageRect keeps
            // CropNSView's normalized-crop math exact — zoom is just a larger imageRect.
            let imgSize = model.processedDisplayImage()
                .map { CGSize(width: $0.width, height: $0.height) }
            let fit = imgSize.map { ViewGeometry.imageRect(forImageSize: $0, in: geo.size) } ?? .zero
            let displayed = ViewGeometry.zoomedImageRect(fit: fit, canvasSize: geo.size,
                                                         zoom: zoom, pan: pan)
            ZStack {
                if model.sourceImage != nil {
                    if model.cleanPreview {
                        // Clean preview: the actual encoded result (format/quality/target-size),
                        // decoded back and fit to the canvas with a file-size badge. No overlay/zoom.
                        QualityPreviewImage()
                    } else {
                        // The base image observes only `model`, so dragging the crop selection
                        // (which republishes `cropState`, not `model`) no longer re-hands the
                        // full-resolution bitmap to SwiftUI's renderer every move — the selection
                        // is drawn natively by CropNSView. Placed at the zoomed rect.
                        CanvasImage()
                            .frame(width: displayed.width, height: displayed.height)
                            .position(x: displayed.midX, y: displayed.midY)
                        if imgSize != nil {
                            CropOverlayView(cropRect: cropBinding, imageRect: displayed,
                                            // The space the selection is measured in (rotated /
                                            // flipped), so its spoken px value matches the readout.
                                            sourcePixelSize: model.cropBaseSize ?? .zero,
                                            lockedAspect: model.aspectRatioValue.map { CGFloat($0) },
                                            rotationActive: model.rotationAngle != 0,
                                            onDragStateChange: { cropState.isDragging = $0 },
                                            onZoom: { factor, anchor in
                                                setZoom(zoom * factor, anchor: anchor,
                                                        canvas: geo.size, fit: fit)
                                            },
                                            onPan: { delta in
                                                pan = ViewGeometry.clampPan(
                                                    CGSize(width: pan.width + delta.width,
                                                           height: pan.height + delta.height),
                                                    fit: fit, canvasSize: geo.size, zoom: zoom)
                                            })
                        }
                    }
                } else {
                    ImageDropZone()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            // Clip so a zoomed-in image doesn't spill past the canvas into the dividers. Applied
            // before the control overlays below so they stay visible/unclipped.
            .clipped()
            // Drag a new image onto the canvas to replace the current one (the in-canvas drop
            // zone only shows before the first image is loaded). Also available via File ▸ Open.
            .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) {
                ImageDropZone.handleDrop($0, into: model)
            }
            .overlay {
                if isDropTargeted && model.sourceImage != nil {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.accentColor, lineWidth: 3)
                }
            }
            .overlay(alignment: .topTrailing) {
                if model.sourceImage != nil {
                    previewToggle
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if model.sourceImage != nil && !model.cleanPreview {
                    zoomControls(canvas: geo.size, fit: fit)
                }
            }
            // Publishes the zoom actions to the menu bar (View ▸ Zoom In/Out/Fit — see
            // CanvasZoomCommands). Scene-scoped, so the commands reach this @State without
            // moving it out of the view.
            .focusedSceneValue(\.canvasZoom, CanvasZoomActions(
                zoomIn:  { setZoom(zoom * Self.zoomStep, anchor: nil, canvas: geo.size, fit: fit) },
                zoomOut: { setZoom(zoom / Self.zoomStep, anchor: nil, canvas: geo.size, fit: fit) },
                fit:     { zoom = 1; pan = .zero },
                canZoomIn:  model.sourceImage != nil && !model.cleanPreview
                            && zoom < Self.maxZoom - 0.001,
                canZoomOut: model.sourceImage != nil && !model.cleanPreview
                            && zoom > Self.minZoom + 0.001,
                canFit:     model.sourceImage != nil && !model.cleanPreview
                            && (zoom != 1 || pan != .zero)))
        }
        // A small inset so the canvas (and the crop overlay, which is positioned from the
        // GeometryReader's size) doesn't butt right up against the toolbar/scale-bar dividers.
        // Applied outside the GeometryReader so geo.size already reflects the inset — keeps the
        // displayed image and the overlay's imageRect in the same coordinate space.
        .padding(8)
    }

    /// Apply a new zoom, clamped to [minZoom, maxZoom]. With an `anchor` (cursor point) the pan is
    /// adjusted so that point stays put (cursor-anchored zoom); without one, the existing pan is
    /// just re-clamped to the new zoom (button zoom, about center).
    private func setZoom(_ newValue: CGFloat, anchor: CGPoint?, canvas: CGSize, fit: CGRect) {
        let clamped = min(max(newValue, Self.minZoom), Self.maxZoom)
        guard clamped != zoom else { return }
        if let anchor {
            pan = ViewGeometry.panForAnchoredZoom(anchor: anchor, canvasSize: canvas, fit: fit,
                                                  oldZoom: zoom, newZoom: clamped, oldPan: pan)
        } else {
            pan = ViewGeometry.clampPan(pan, fit: fit, canvasSize: canvas, zoom: clamped)
        }
        zoom = clamped
    }

    /// Canvas zoom controls (−, %, +, Fit). Bottom-trailing of the canvas; scroll/pinch and
    /// ⌥-drag drive the same state directly from CropNSView.
    private func zoomControls(canvas: CGSize, fit: CGRect) -> some View {
        HStack(spacing: 8) {
            Button { setZoom(zoom / Self.zoomStep, anchor: nil, canvas: canvas, fit: fit) } label: {
                Image(systemName: "minus.magnifyingglass")
            }
            .disabled(zoom <= Self.minZoom + 0.001)
            .accessibilityLabel("Zoom out")
            .help("Zoom out")
            Text("\(Int((zoom * 100).rounded()))%")
                .font(.caption).monospacedDigit().frame(width: 42)
            Button { setZoom(zoom * Self.zoomStep, anchor: nil, canvas: canvas, fit: fit) } label: {
                Image(systemName: "plus.magnifyingglass")
            }
            .disabled(zoom >= Self.maxZoom - 0.001)
            .accessibilityLabel("Zoom in")
            .help("Zoom in")
            Button("Fit") { zoom = 1; pan = .zero }
                .disabled(zoom == 1 && pan == .zero)
                .help("Fit to window")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .padding(10)
        .help("Zoom: pinch, ⌘+scroll, or ± / Fit. Pan: two-finger scroll (or ⌥-drag) when zoomed in.")
    }

    /// Toggles the canvas between editing (crop overlay visible) and a clean preview of the
    /// actual encoded result (with its file size). Styled like the Flip toggles, so its
    /// highlighted state signals that preview mode is active.
    private var previewToggle: some View {
        Toggle(isOn: $model.cleanPreview) {
            Label("Preview", systemImage: "eye")
        }
        .toggleStyle(.button)
        .padding(10)
        .help("Preview the encoded result and its file size (hides the crop overlay)")
    }
}

/// The base canvas image (source with rotation/flip/effects applied). Observes only `AppModel`,
/// so a crop-selection drag — which republishes `CropState`, not `AppModel` — does not re-render
/// it. This keeps the full-resolution bitmap from being re-handed to the renderer every move;
/// the selection itself is drawn natively by CropNSView.
private struct CanvasImage: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if let img = model.processedDisplayImage() {
            Image(img, scale: 1.0, label: Text("Edited image"))
                .resizable()
                .aspectRatio(contentMode: .fit)
        }
    }
}

// MARK: - View ▸ Zoom menu plumbing

/// The canvas zoom actions + availability, published scene-wide so the View-menu commands
/// (CanvasZoomCommands in PicClipApp) can drive ContentView's @State zoom without the state
/// moving out of the view. Rebuilt each layout pass — the closures capture the current
/// canvas/fit geometry.
struct CanvasZoomActions {
    var zoomIn: () -> Void
    var zoomOut: () -> Void
    var fit: () -> Void
    var canZoomIn: Bool
    var canZoomOut: Bool
    var canFit: Bool
}

extension FocusedValues {
    var canvasZoom: CanvasZoomActions? {
        get { self[CanvasZoomKey.self] }
        set { self[CanvasZoomKey.self] = newValue }
    }
    private struct CanvasZoomKey: FocusedValueKey {
        typealias Value = CanvasZoomActions
    }
}

/// The editable live output-size fields (W × H px). Observes `cropState`, so a crop drag
/// re-renders only this small view — not the toolbar/canvas/export. Reads go through
/// `ViewGeometry.outputPixelSize` (the same size the export targets) so the readout matches the
/// saved file; typing a value sets the uniform scale to hit it, clamped to the 10–400% range.
private struct OutputSizeFields: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var cropState: CropState

    var body: some View {
        // While the selection is being dragged, the readout re-renders dozens of times/sec. An
        // NSTextField-backed editable `TextField` is expensive to reconcile at that rate (it was
        // the crop-drag stutter), so show a cheap `Text` during the drag and restore the editable
        // fields the instant it ends. The numbers stay live throughout.
        Group {
            if cropState.isDragging {
                liveReadout
            } else {
                editableFields
            }
        }
    }

    /// The cheap, non-editable size readout shown while dragging — plain `Text` (no NSTextField),
    /// but wrapped in the SAME bordered box as the editable fields so nothing shifts on drag
    /// start/end. Uses `Text(verbatim:)` so the integer isn't routed through SwiftUI's
    /// `LocalizedStringKey` interpolation, which would add a locale thousands separator
    /// ("1000" → "1,000") — matching the `.grouping(.never)` on the editable fields.
    private var liveReadout: some View {
        Group {
            sizeBox { Text(verbatim: "\(currentWidth)") }
            Text("×").foregroundStyle(.secondary)
            sizeBox { Text(verbatim: "\(currentHeight)") }
            Text("px").foregroundStyle(.secondary).font(.caption)
        }
    }

    /// The editable W × H fields shown when not dragging — typing a value sets the uniform scale.
    /// Uses the same `sizeBox` as the live readout (a plain TextField inside it), so swapping
    /// between this and `liveReadout` produces no border/size shift.
    private var editableFields: some View {
        Group {
            sizeBox {
                TextField("", value: outputWidthBinding, format: .number.grouping(.never))
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Output width in pixels")
                    .help("Output width in pixels — sets the scale, keeping the crop's aspect ratio")
            }
            Text("×").foregroundStyle(.secondary)
            sizeBox {
                TextField("", value: outputHeightBinding, format: .number.grouping(.never))
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Output height in pixels")
                    .help("Output height in pixels — sets the scale, keeping the crop's aspect ratio")
            }
            Text("px").foregroundStyle(.secondary).font(.caption)
        }
    }

    /// A fixed-size, rounded-border box used identically for both the live `Text` and the editable
    /// `TextField`, so the readout's footprint never changes between dragging and idle.
    @ViewBuilder private func sizeBox<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: 54, height: 22, alignment: .trailing)
            .padding(.horizontal, 5)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .textBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(nsColor: .separatorColor)))
    }

    /// The current output width/height in px (same source the export targets), or 0 with no image.
    private var currentWidth: Int { currentOutputSize?.width ?? 0 }
    private var currentHeight: Int { currentOutputSize?.height ?? 0 }
    private var currentOutputSize: (width: Int, height: Int)? {
        guard let base = model.cropBaseSize else { return nil }
        return ViewGeometry.outputPixelSize(sourceWidth: Int(base.width),
                                            sourceHeight: Int(base.height),
                                            crop: cropState.rect, scale: model.scaleFactor)
    }

    /// The crop's output size at 100% scale (the displayed image's dims × normalized crop), nil
    /// with no image. Measured against `cropBaseSize`, not the raw source: the selection is drawn
    /// on the rotated/flipped image, which is a different size once rotation is applied.
    private var baseOutputSize: (w: Double, h: Double)? {
        guard let base = model.cropBaseSize else { return nil }
        let w = Double(base.width)  * cropState.rect.width
        let h = Double(base.height) * cropState.rect.height
        guard w > 0, h > 0 else { return nil }
        return (w, h)
    }

    private var outputWidthBinding: Binding<Int> {
        Binding(
            get: { currentWidth },
            set: { newW in
                guard let base = baseOutputSize, newW > 0 else { return }
                model.scaleFactor = min(max(Double(newW) / base.w, 0.1), 4.0)
            }
        )
    }

    private var outputHeightBinding: Binding<Int> {
        Binding(
            get: { currentHeight },
            set: { newH in
                guard let base = baseOutputSize, newH > 0 else { return }
                model.scaleFactor = min(max(Double(newH) / base.h, 0.1), 4.0)
            }
        )
    }
}
