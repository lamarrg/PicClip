import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var cropState: CropState
    @State private var isDropTargeted = false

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
        .onChange(of: model.imageGeneration) { _ in
            cropState.rect = CGRect(x: 0, y: 0, width: 1, height: 1)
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
            Text("\(Int(model.scaleFactor * 100))%")
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
            if model.sourceImage != nil {
                Divider().frame(height: 16)
                // Editable output size: type a target width or height in px and the scale is
                // set to produce it, holding the crop's aspect ratio (the other axis follows).
                TextField("", value: outputWidthBinding, format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 64)
                    .help("Output width in pixels — sets the scale, keeping the crop's aspect ratio")
                Text("×").foregroundStyle(.secondary)
                TextField("", value: outputHeightBinding, format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 64)
                    .help("Output height in pixels — sets the scale, keeping the crop's aspect ratio")
                Text("px").foregroundStyle(.secondary).font(.caption)
            }
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// The crop's output size at 100% scale (the source dimensions times the normalized crop),
    /// nil when there's no image. The editable px fields convert against this.
    private var baseOutputSize: (w: Double, h: Double)? {
        guard let img = model.sourceImage else { return nil }
        let w = Double(img.width)  * cropState.rect.width
        let h = Double(img.height) * cropState.rect.height
        guard w > 0, h > 0 else { return nil }
        return (w, h)
    }

    /// Output width in px ↔ scale. Reading goes through `ViewGeometry.outputPixelSize` — the same
    /// function the export pipeline targets — so the readout matches the saved file exactly.
    /// Typing sets the scale to hit that width, clamped to the slider's 10–400% range.
    private var outputWidthBinding: Binding<Int> {
        Binding(
            get: {
                guard let img = model.sourceImage else { return 0 }
                return ViewGeometry.outputPixelSize(sourceWidth: img.width, sourceHeight: img.height,
                                                    crop: cropState.rect, scale: model.scaleFactor).width
            },
            set: { newW in
                guard let base = baseOutputSize, newW > 0 else { return }
                model.scaleFactor = min(max(Double(newW) / base.w, 0.1), 4.0)
            }
        )
    }

    /// Output height in px ↔ scale (mirror of `outputWidthBinding`).
    private var outputHeightBinding: Binding<Int> {
        Binding(
            get: {
                guard let img = model.sourceImage else { return 0 }
                return ViewGeometry.outputPixelSize(sourceWidth: img.width, sourceHeight: img.height,
                                                    crop: cropState.rect, scale: model.scaleFactor).height
            },
            set: { newH in
                guard let base = baseOutputSize, newH > 0 else { return }
                model.scaleFactor = min(max(Double(newH) / base.h, 0.1), 4.0)
            }
        )
    }

    // MARK: - Image area

    private var imageArea: some View {
        GeometryReader { geo in
            ZStack {
                if let img = model.processedDisplayImage() {
                    if model.cleanPreview {
                        // Clean preview: the cropped result, fit to the canvas, no overlay.
                        let result = ImageProcessor.cropImage(img, to: cropState.rect) ?? img
                        Image(result, scale: 1.0, label: Text(""))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        let imgSize = CGSize(width: img.width, height: img.height)
                        let imgRect = ViewGeometry.imageRect(forImageSize: imgSize, in: geo.size)

                        Image(img, scale: 1.0, label: Text(""))
                            .resizable()
                            .aspectRatio(contentMode: .fit)

                        CropOverlayView(cropRect: $cropState.rect, imageRect: imgRect,
                                        lockedAspect: model.aspectRatioValue.map { CGFloat($0) },
                                        rotationActive: model.rotationAngle != 0)
                    }
                } else {
                    ImageDropZone()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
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
        }
    }

    /// Toggles the canvas between editing (crop overlay visible) and a clean preview of
    /// the cropped result. Styled like the Flip toggles, so its highlighted state signals
    /// that preview mode is active.
    private var previewToggle: some View {
        Toggle(isOn: $model.cleanPreview) {
            Label("Preview", systemImage: "eye")
        }
        .toggleStyle(.button)
        .padding(10)
        .help("Preview the cropped result (hides the crop overlay)")
    }
}
