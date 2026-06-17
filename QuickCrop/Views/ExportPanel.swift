import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ExportPanel: View {
    @EnvironmentObject var model: AppModel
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

            Spacer()

            if let err = exportError {
                Text(err)
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            Button(action: doExport) {
                if isExporting {
                    ProgressView().scaleEffect(0.6)
                } else {
                    Label("Save…", systemImage: "arrow.down.doc")
                }
            }
            .disabled(model.sourceImage == nil || isExporting)
            .keyboardShortcut("s", modifiers: .command)

            DragToExportButton()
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
                img = ImageProcessor.cropImage(img, to: model.cropRect) ?? img
                if model.rotationAngle != 0 {
                    img = ImageProcessor.rotateImage(img, degrees: model.rotationAngle) ?? img
                }
                if model.flipHorizontal || model.flipVertical {
                    img = ImageProcessor.flipImage(img, horizontal: model.flipHorizontal,
                                                   vertical: model.flipVertical) ?? img
                }
                if model.scaleFactor != 1.0 {
                    img = ImageProcessor.scaleImage(img, factor: model.scaleFactor) ?? img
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

                let data: Data
                if model.exportFormat == .jpeg,
                   let kb = Int(model.targetFileSizeKB), kb > 0 {
                    data = try ImageExporter.encodeJPEGToTargetSize(
                        img, targetBytes: kb * 1024, metadata: model.sourceMetadata
                    )
                } else {
                    data = try ImageExporter.encode(
                        img,
                        format: model.exportFormat,
                        quality: model.jpegQuality,
                        metadata: model.sourceMetadata
                    )
                }
                SavePanelHandler.save(data: data, format: model.exportFormat)
            } catch {
                exportError = error.localizedDescription
            }
        }
    }

    func buildExportData() -> (data: Data, format: ExportFormat)? {
        guard var img = model.sourceImage else { return nil }
        img = ImageProcessor.cropImage(img, to: model.cropRect) ?? img
        if model.rotationAngle != 0 {
            img = ImageProcessor.rotateImage(img, degrees: model.rotationAngle) ?? img
        }
        if model.flipHorizontal || model.flipVertical {
            img = ImageProcessor.flipImage(img, horizontal: model.flipHorizontal,
                                           vertical: model.flipVertical) ?? img
        }
        if model.scaleFactor != 1.0 {
            img = ImageProcessor.scaleImage(img, factor: model.scaleFactor) ?? img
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
        let data = try? ImageExporter.encode(img, format: model.exportFormat,
                                             quality: model.jpegQuality,
                                             metadata: model.sourceMetadata)
        return data.map { ($0, model.exportFormat) }
    }
}

// MARK: - Drag handle

struct DragToExportButton: NSViewRepresentable {
    @EnvironmentObject var model: AppModel

    func makeNSView(context: Context) -> DragHandleView {
        let view = DragHandleView()
        view.dragDataProvider = { [model] in buildData(model: model) }
        return view
    }

    func updateNSView(_ nsView: DragHandleView, context: Context) {
        nsView.dragDataProvider = { [model] in buildData(model: model) }
    }

    @MainActor
    private func buildData(model: AppModel) -> (data: Data, format: ExportFormat)? {
        guard var img = model.sourceImage else { return nil }
        img = ImageProcessor.cropImage(img, to: model.cropRect) ?? img
        if model.rotationAngle != 0 {
            img = ImageProcessor.rotateImage(img, degrees: model.rotationAngle) ?? img
        }
        if model.flipHorizontal || model.flipVertical {
            img = ImageProcessor.flipImage(img, horizontal: model.flipHorizontal,
                                           vertical: model.flipVertical) ?? img
        }
        if model.scaleFactor != 1.0 {
            img = ImageProcessor.scaleImage(img, factor: model.scaleFactor) ?? img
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
        let data = try? ImageExporter.encode(img, format: model.exportFormat,
                                             quality: model.jpegQuality,
                                             metadata: model.sourceMetadata)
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
        let utType: UTType
        switch format {
        case .jpeg: utType = .jpeg
        case .png:  utType = .png
        case .tiff: utType = .tiff
        case .gif:  utType = UTType(filenameExtension: "gif") ?? .image
        case .webp: utType = .webP
        }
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
