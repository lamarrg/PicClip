import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var effectsPanel = FloatingPanelController()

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
                ExportPanel()
            }
        }
        .frame(minWidth: 900, minHeight: 650)
        .onChange(of: model.effectsDetached) { detached in
            if detached { effectsPanel.present(model: model) }
            else { effectsPanel.dismiss() }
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
            if let dims = outputDimensions() {
                Divider().frame(height: 16)
                Text("\(dims.width) × \(dims.height) px")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func outputDimensions() -> (width: Int, height: Int)? {
        guard let img = model.sourceImage else { return nil }
        let w = Int(Double(img.width)  * model.cropRect.width  * model.scaleFactor)
        let h = Int(Double(img.height) * model.cropRect.height * model.scaleFactor)
        return (max(1, w), max(1, h))
    }

    // MARK: - Image area

    private var imageArea: some View {
        GeometryReader { geo in
            ZStack {
                if let img = processedDisplayImage() {
                    if model.cleanPreview {
                        // Clean preview: the cropped result, fit to the canvas, no overlay.
                        let result = ImageProcessor.cropImage(img, to: model.cropRect) ?? img
                        Image(result, scale: 1.0, label: Text(""))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        let imgSize = CGSize(width: img.width, height: img.height)
                        let imgRect = ViewGeometry.imageRect(forImageSize: imgSize, in: geo.size)

                        Image(img, scale: 1.0, label: Text(""))
                            .resizable()
                            .aspectRatio(contentMode: .fit)

                        CropOverlayView(cropRect: $model.cropRect, imageRect: imgRect,
                                        lockedAspect: model.aspectRatioValue.map { CGFloat($0) })
                    }
                } else {
                    ImageDropZone()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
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

    /// Display image: rotation + flip + effects for preview.
    /// Crop shown via overlay; scale not applied to display copy.
    private func processedDisplayImage() -> CGImage? {
        guard var img = model.sourceImage else { return nil }
        if model.rotationAngle != 0 {
            img = ImageProcessor.rotateImage(img, degrees: model.rotationAngle) ?? img
        }
        if model.flipHorizontal || model.flipVertical {
            img = ImageProcessor.flipImage(img, horizontal: model.flipHorizontal,
                                           vertical: model.flipVertical) ?? img
        }
        if model.sharpenAmount > 0 {
            img = ImageProcessor.sharpenImage(img, amount: model.sharpenAmount) ?? img
        }
        img = ImageProcessor.applyRGB(img, red: model.redMultiplier,
                                      green: model.greenMultiplier,
                                      blue: model.blueMultiplier) ?? img
        if model.grayscaleAmount > 0 {
            img = ImageProcessor.applyGrayscale(img, amount: model.grayscaleAmount) ?? img
        }
        if model.sepiaAmount > 0 {
            img = ImageProcessor.applySepia(img, amount: model.sepiaAmount) ?? img
        }
        return img
    }
}
