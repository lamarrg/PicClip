import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ExportPanel: View {
    @EnvironmentObject var model: AppModel
    // Held as a plain reference, not @ObservedObject/@EnvironmentObject, so this view does
    // NOT re-render while the crop is dragged. The current rect is read at export time only.
    let cropState: CropState
    @State private var exportError: String?
    @State private var isExporting = false

    var body: some View {
        HStack(spacing: 14) {
            Text("Export as")
                .foregroundStyle(.secondary)
                .font(.caption)

            Picker("", selection: $model.exportFormat) {
                ForEach(ExportFormat.allCases) { fmt in
                    Text(fmt.rawValue).tag(fmt)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 250)

            if model.exportFormat == .jpeg || model.exportFormat == .webp {
                Divider().frame(height: 20)
                Text("Quality")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                Slider(value: $model.jpegQuality, in: 0.1...1.0)
                    .frame(width: 100)
                Text("\(Int(model.jpegQuality * 100))%")
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(width: 44, alignment: .trailing)
            }

            if model.exportFormat == .jpeg {
                Divider().frame(height: 20)
                Text("Max KB")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("unlimited", text: $model.targetFileSizeKB)
                    .frame(width: 70)
                    .textFieldStyle(.roundedBorder)
            }

            // WebP never carries metadata (libwebp simple encoder), so the toggle is moot there.
            if model.exportFormat != .webp {
                Divider().frame(height: 20)
                Toggle("Metadata", isOn: $model.includeMetadata)
                    .help("Include EXIF/GPS metadata in the saved file. Turn off to strip location and camera info.")
            }

            Spacer()

            if let err = exportError {
                Text(err)
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            Button(action: doExport) {
                // Keep the label always laid out so the button's size is constant; overlay the
                // spinner during export (label hidden via opacity) so pressing Save doesn't
                // resize the button and reflow the row.
                Label("Save…", systemImage: "arrow.down.doc")
                    .opacity(isExporting ? 0 : 1)
                    .overlay {
                        if isExporting {
                            ProgressView().scaleEffect(0.6)
                        }
                    }
            }
            .disabled(model.sourceImage == nil || isExporting)
            .keyboardShortcut("s", modifiers: .command)

            DragToExportButton(cropState: cropState)
                .frame(width: 64, height: 24)
                .disabled(model.sourceImage == nil)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func doExport() {
        guard let source = model.sourceImage else { return }
        isExporting = true
        exportError = nil

        Task { @MainActor in
            defer { isExporting = false }
            do {
                var img = source
                img = ImageProcessor.cropImage(img, to: cropState.rect) ?? img
                if model.rotationAngle != 0 {
                    img = ImageProcessor.rotateImage(img, degrees: model.rotationAngle) ?? img
                }
                if model.flipHorizontal || model.flipVertical {
                    img = ImageProcessor.flipImage(img, horizontal: model.flipHorizontal,
                                                   vertical: model.flipVertical) ?? img
                }
                img = resizedToOutput(img, source: source, model: model, crop: cropState.rect)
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

                let meta = model.includeMetadata ? model.sourceMetadata : [:]
                let data: Data
                if model.exportFormat == .jpeg,
                   let kb = Int(model.targetFileSizeKB), kb > 0 {
                    data = try ImageExporter.encodeJPEGToTargetSize(
                        img, targetBytes: kb * 1024, metadata: meta
                    )
                } else {
                    data = try ImageExporter.encode(
                        img,
                        format: model.exportFormat,
                        quality: model.jpegQuality,
                        metadata: meta
                    )
                }
                SavePanelHandler.save(data: data, format: model.exportFormat)
            } catch {
                exportError = error.localizedDescription
            }
        }
    }

}

/// Size the cropped (and possibly rotated/flipped) image to the exact dimensions shown in the
/// size readout. With no rotation the image is resized straight to `ViewGeometry.outputPixelSize`,
/// which corrects the sub-pixel drift that integer cropping + a float scale factor would otherwise
/// leave (so a locked 1000:300 lands on exactly 1000×300, matching the readout). Under an arbitrary
/// rotation the image has already been rotated to a different bounding box and the readout is
/// rotation-unaware (a documented quirk), so fall back to the uniform scale factor there.
@MainActor
private func resizedToOutput(_ img: CGImage, source: CGImage,
                             model: AppModel, crop: CGRect) -> CGImage {
    if model.rotationAngle != 0 {
        guard model.scaleFactor != 1.0 else { return img }
        return ImageProcessor.scaleImage(img, factor: model.scaleFactor) ?? img
    }
    let target = ViewGeometry.outputPixelSize(sourceWidth: source.width, sourceHeight: source.height,
                                              crop: crop, scale: model.scaleFactor)
    guard img.width != target.width || img.height != target.height else { return img }
    return ImageProcessor.resize(img, toWidth: target.width, height: target.height) ?? img
}

// MARK: - Drag handle

struct DragToExportButton: NSViewRepresentable {
    @EnvironmentObject var model: AppModel
    let cropState: CropState

    func makeNSView(context: Context) -> DragHandleView {
        let view = DragHandleView()
        view.dragDataProvider = { [model, cropState] in buildData(model: model, cropState: cropState) }
        return view
    }

    func updateNSView(_ nsView: DragHandleView, context: Context) {
        nsView.dragDataProvider = { [model, cropState] in buildData(model: model, cropState: cropState) }
    }

    @MainActor
    private func buildData(model: AppModel, cropState: CropState) -> (data: Data, format: ExportFormat)? {
        guard let source = model.sourceImage else { return nil }
        var img = source
        img = ImageProcessor.cropImage(img, to: cropState.rect) ?? img
        if model.rotationAngle != 0 {
            img = ImageProcessor.rotateImage(img, degrees: model.rotationAngle) ?? img
        }
        if model.flipHorizontal || model.flipVertical {
            img = ImageProcessor.flipImage(img, horizontal: model.flipHorizontal,
                                           vertical: model.flipVertical) ?? img
        }
        img = resizedToOutput(img, source: source, model: model, crop: cropState.rect)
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
        let meta = model.includeMetadata ? model.sourceMetadata : [:]
        let data = try? ImageExporter.encode(img, format: model.exportFormat,
                                             quality: model.jpegQuality,
                                             metadata: meta)
        return data.map { ($0, model.exportFormat) }
    }
}

final class DragHandleView: NSView, NSDraggingSource {
    var dragDataProvider: (() -> (data: Data, format: ExportFormat)?)?
    private var downEvent: NSEvent?
    private var activeDragDelegate: DragOutProvider?

    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondaryLabelColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4).fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 11)
        ]
        ("⠿ Drag" as NSString).draw(in: bounds.insetBy(dx: 6, dy: 4), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) { downEvent = event }

    override func mouseDragged(with event: NSEvent) {
        guard let de = downEvent,
              let (data, format) = dragDataProvider?() else { return }
        let utType = format.utType
        let delegate = DragOutProvider(data: data, format: format)
        activeDragDelegate = delegate
        let provider  = NSFilePromiseProvider(fileType: utType.identifier, delegate: delegate)
        let item      = NSDraggingItem(pasteboardWriter: provider)
        item.setDraggingFrame(bounds, contents: NSImage(size: bounds.size))
        beginDraggingSession(with: [item], event: de, source: self)
        downEvent = nil
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation { .copy }

    override var intrinsicContentSize: NSSize { NSSize(width: 64, height: 24) }
}
