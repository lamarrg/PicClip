import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ExportPanel: View {
    @EnvironmentObject var model: AppModel
    // Held as a plain reference, not @ObservedObject/@EnvironmentObject, so this view does
    // NOT re-render while the crop is dragged. The current rect is read at export time only.
    let cropState: CropState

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
            .accessibilityLabel("Export format")

            if model.exportFormat.isQualityControlled {
                Divider().frame(height: 20)
                Text("Quality")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                Slider(value: $model.jpegQuality, in: 0.1...1.0)
                    .frame(width: 100)
                    .accessibilityLabel("Quality")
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
                    .accessibilityLabel("Maximum file size in kilobytes")
            }

            // Shown only for formats that actually embed metadata. PNG-8 goes through the
            // libimagequant quantizer, which writes none, so the toggle is hidden there.
            if model.exportFormat.carriesMetadata {
                Divider().frame(height: 20)
                Toggle("Metadata", isOn: $model.includeMetadata)
                    .help("Include EXIF/GPS metadata in the saved file. Turn off to strip location and camera info.")
            }

            Spacer()

            if let err = model.exportError {
                Text(err)
                    .foregroundStyle(.red)
                    .font(.caption)
                    .lineLimit(1)
            }

            Button { model.performSave(crop: cropState.rect) } label: {
                // Keep the label always laid out so the button's size is constant; overlay the
                // spinner during export (label hidden via opacity) so pressing Save doesn't
                // resize the button and reflow the row.
                Label("Save…", systemImage: "arrow.down.doc")
                    .opacity(model.isExporting ? 0 : 1)
                    .overlay {
                        if model.isExporting {
                            ProgressView().scaleEffect(0.6)
                        }
                    }
            }
            .disabled(model.sourceImage == nil || model.isExporting)
            // ⌘S lives on the File ▸ Save… menu item (QuickCropApp), which calls the same
            // model.performSave — a second shortcut here would lose the key-equivalent race.

            DragToExportButton(cropState: cropState)
                .frame(width: 64, height: 24)
                .disabled(model.sourceImage == nil)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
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
        // Semantic fill/text pair so both light and dark mode read correctly — the previous
        // secondaryLabelColor fill + fixed white text was white-on-light-gray in dark mode.
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        NSColor.controlColor.setFill()
        shape.fill()
        NSColor.separatorColor.setStroke()
        shape.lineWidth = 1
        shape.stroke()
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.labelColor,
            .font: NSFont.systemFont(ofSize: 11)
        ]
        ("⠿ Drag" as NSString).draw(in: bounds.insetBy(dx: 6, dy: 4), withAttributes: attrs)
    }

    // MARK: - Accessibility (a bare NSView exposes nothing to VoiceOver)

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { "Drag to export" }
    override func accessibilityHelp() -> String? {
        "Drag this to Finder or Mail to export the image, or use Save (Command-S)"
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
        // Show the promised file's type icon under the cursor — `NSImage(size:)` has no
        // representations, so the drag was invisible (nothing appears to be dragged).
        let icon = NSWorkspace.shared.icon(for: utType)
        icon.size = NSSize(width: 32, height: 32)
        let dragFrame = NSRect(x: bounds.midX - 16, y: bounds.midY - 16, width: 32, height: 32)
        item.setDraggingFrame(dragFrame, contents: icon)
        beginDraggingSession(with: [item], event: de, source: self)
        downEvent = nil
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation { .copy }

    override var intrinsicContentSize: NSSize { NSSize(width: 64, height: 24) }
}
