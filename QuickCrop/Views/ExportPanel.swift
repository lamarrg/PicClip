import SwiftUI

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
            .frame(width: 200)

            if model.exportFormat == .jpeg {
                Divider().frame(height: 20)
                Text("Quality")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                Slider(value: $model.jpegQuality, in: 0.1...1.0)
                    .frame(width: 100)
                Text("\(Int(model.jpegQuality * 100))%")
                    .monospacedDigit()
                    .frame(width: 36)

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
                if model.desaturate {
                    img = ImageProcessor.desaturateImage(img) ?? img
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
}
