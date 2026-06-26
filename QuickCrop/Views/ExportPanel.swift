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
                ForEach(ExportFormat.available) { fmt in
                    Text(fmt.rawValue).tag(fmt)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: CGFloat(ExportFormat.available.count) * 50)

            if model.exportFormat.isQualityControlled {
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

            // Shown only for formats that actually embed metadata. PNG-8 goes through the
            // libimagequant quantizer, which writes none, so the toggle is hidden there.
            if model.exportFormat.carriesMetadata {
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
        guard model.sourceImage != nil else { return }
        isExporting = true
        exportError = nil

        Task { @MainActor in
            defer { isExporting = false }
            do {
                guard let data = try model.encodedExportData(crop: cropState.rect) else { return }
                SavePanelHandler.save(data: data, format: model.exportFormat)
            } catch {
                exportError = error.localizedDescription
            }
        }
    }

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
        guard let data = try? model.encodedExportData(crop: cropState.rect) else { return nil }
        return (data, model.exportFormat)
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
