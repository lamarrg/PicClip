import SwiftUI

/// The decoded result of encoding the current edit to the selected format/quality (or target
/// size), plus the encoded byte count. Driven by `QualityPreviewImage`; lives only while the
/// Preview toggle is on, so the (potentially expensive) encode work happens only in preview mode.
@MainActor
final class QualityPreview: ObservableObject {
    @Published var image: CGImage?       // the encoded-then-decoded result (real artifacts)
    @Published var byteCount: Int?       // encoded file size in bytes
    @Published var error: String?        // e.g. an unreachable target size
    @Published var isRendering = false
}

/// Clean preview that shows the *actual encoded result* — it builds the export-ready image, encodes
/// it to the chosen format/quality (or Max-KB target), decodes it back, and displays that, fit to
/// the canvas, with a badge showing the format, output dimensions, and encoded file size. Unlike a
/// geometry-only preview this reflects real compression artifacts *and* the output scale, so it
/// matches what Save/Drag will write.
///
/// The encode is debounced via `.task(id:)`: any edit changes `requestKey`, which cancels the
/// in-flight task and starts a fresh one after a short delay, coalescing rapid slider changes. The
/// export-ready image is built on the main actor (it reads model state, same cost as the canvas
/// render), then the encode+decode runs off the main thread (the target-size search is up to 20
/// encodes).
struct QualityPreviewImage: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var cropState: CropState
    @StateObject private var preview = QualityPreview()

    private static let debounceNanos: UInt64 = 250_000_000  // 0.25s

    var body: some View {
        ZStack {
            if let img = preview.image {
                Image(img, scale: 1.0, label: Text("Encoded preview"))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else if let fallback = geometryFallback {
                // Shown only until the first encode lands (no blank flash); afterwards the previous
                // encoded image stays put while a new one renders.
                Image(fallback, scale: 1.0, label: Text("Cropped preview"))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            }
        }
        .overlay(alignment: .bottomLeading) { badge }
        .task(id: requestKey) { await refresh() }
    }

    // MARK: - Badge

    @ViewBuilder private var badge: some View {
        if preview.isRendering || preview.error != nil || preview.byteCount != nil {
            HStack(spacing: 8) {
                if preview.isRendering {
                    ProgressView().controlSize(.small)
                    Text("Rendering preview…").foregroundStyle(.secondary)
                } else if let err = preview.error {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(err)
                } else if let bytes = preview.byteCount {
                    Text(model.exportFormat.rawValue).fontWeight(.semibold)
                    if let img = preview.image {
                        Text(verbatim: "\(img.width) × \(img.height) px").foregroundStyle(.secondary)
                    }
                    Text(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
                        .monospacedDigit()
                }
            }
            .font(.caption)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.thinMaterial, in: Capsule())
            .padding(12)
            .help("The encoded result and its file size — what Save / Drag will produce.")
        }
    }

    // MARK: - Rendering

    /// The geometry-only cropped image (effects applied, no encode), shown only before the first
    /// encoded result is available so the canvas isn't blank during the initial render.
    private var geometryFallback: CGImage? {
        guard let img = model.processedDisplayImage() else { return nil }
        return ImageProcessor.cropImage(img, to: cropState.rect) ?? img
    }

    /// Everything that changes the encoded output. A change cancels and restarts the `.task`,
    /// giving debounced re-encode-on-edit.
    private var requestKey: PreviewKey {
        PreviewKey(generation: model.imageGeneration, crop: cropState.rect,
                   rotation: model.rotationAngle, flipH: model.flipHorizontal, flipV: model.flipVertical,
                   scale: model.scaleFactor, sharpen: model.sharpenAmount, gray: model.grayscaleAmount,
                   sepia: model.sepiaAmount, red: model.redMultiplier, green: model.greenMultiplier,
                   blue: model.blueMultiplier, format: model.exportFormat, quality: model.jpegQuality,
                   targetKB: model.targetFileSizeKB, includeMetadata: model.includeMetadata)
    }

    @MainActor
    private func refresh() async {
        guard model.sourceImage != nil else {
            preview.image = nil; preview.byteCount = nil; preview.error = nil; preview.isRendering = false
            return
        }
        preview.isRendering = true

        // Debounce: a fresh edit cancels this task before the sleep elapses, so only the latest
        // settled state is encoded.
        try? await Task.sleep(nanoseconds: Self.debounceNanos)
        if Task.isCancelled { return }

        // Build the export-ready image on the main actor (reads model state); then encode+decode
        // off the main thread.
        guard let img = model.exportImage(crop: cropState.rect) else {
            preview.isRendering = false
            return
        }
        let format = model.exportFormat
        let quality = model.jpegQuality
        let targetBytes = model.targetByteBudget
        let metadata = model.exportMetadata

        let outcome: (image: CGImage?, byteCount: Int?, error: String?)
        if format == .pngLossy {
            // PNG-8 quantizes via the CQuantPNG seam (libimagequant + libspng) — a pure, UI-free
            // function, so it runs off the main thread like the other formats. Encode → decode back
            // so the preview shows the real quantized result and its file size.
            outcome = await Task.detached(priority: .userInitiated) {
                do {
                    let data = try LossyPNGEncoder.encode(img, quality: quality)
                    guard let decoded = ImageExporter.decode(data) else {
                        return (nil, data.count, "Couldn't decode the encoded preview.")
                    }
                    return (decoded, data.count, nil)
                } catch {
                    return (nil, nil, error.localizedDescription)
                }
            }.value
        } else {
            outcome = await Task.detached(priority: .userInitiated) {
                do {
                    let r = try ImageExporter.encodeAndDecode(img, format: format, quality: quality,
                                                              targetBytes: targetBytes, metadata: metadata)
                    if r.image == nil { return (nil, r.byteCount, "Couldn't decode the encoded preview.") }
                    return (r.image, r.byteCount, nil)
                } catch {
                    return (nil, nil, error.localizedDescription)
                }
            }.value
        }

        if Task.isCancelled { return }
        preview.image = outcome.image
        preview.byteCount = outcome.byteCount
        preview.error = outcome.error
        preview.isRendering = false
    }
}

/// The inputs that change the encoded preview output. Equatable so it can drive `.task(id:)`.
private struct PreviewKey: Equatable {
    var generation: Int
    var crop: CGRect
    var rotation: Double
    var flipH: Bool
    var flipV: Bool
    var scale: Double
    var sharpen: Double
    var gray: Double
    var sepia: Double
    var red: Double
    var green: Double
    var blue: Double
    var format: ExportFormat
    var quality: Double
    var targetKB: String
    var includeMetadata: Bool
}
