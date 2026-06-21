import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

struct ImageDropZone: View {
    @EnvironmentObject var model: AppModel
    @State private var isTargeted = false

    var body: some View {
        ZStack {
            if let img = model.sourceImage {
                Image(img, scale: 1.0, label: Text("Source image"))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                dropPrompt
            }
        }
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL, .image], isTargeted: $isTargeted) {
            ImageDropZone.handleDrop($0, into: model)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isTargeted ? Color.accentColor : Color.clear, lineWidth: 2)
        )
    }

    private var dropPrompt: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text("Drop an image here")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("or paste an image via Edit ▸ Paste Image")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Button("Open Image…") { ImageDropZone.openPanel(into: model) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Reusable loading (also used by the File ▸ Open command and the canvas
    // drag-to-replace, so a new image can be loaded after one is already open).

    @discardableResult
    static func handleDrop(_ providers: [NSItemProvider], into model: AppModel) -> Bool {
        guard let provider = providers.first else { return false }

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                Task { @MainActor in loadImage(from: url, into: model) }
            }
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data,
                      let nsImage = NSImage(data: data),
                      let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
                else { return }
                Task { @MainActor in model.loadImage(cgImage) }
            }
            return true
        }

        return false
    }

    static func openPanel(into model: AppModel) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .jpeg, .png, .tiff, .gif,
                                     UTType(filenameExtension: "heic") ?? .image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadImage(from: url, into: model)
    }

    @MainActor
    static func loadImage(from url: URL, into model: AppModel) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        let meta = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? [:]
        model.loadImage(cgImage, metadata: meta)
    }

    /// Load an image from the general pasteboard (⌘V). Tries, in order: a copied image file
    /// (Finder), raw image data (screenshot / copied from a browser), then NSImage's own
    /// pasteboard reading. The file and data paths go through CGImageSource so EXIF/orientation
    /// is honored exactly like an opened file. Returns false if the clipboard holds no image.
    @MainActor
    @discardableResult
    static func paste(into model: AppModel) -> Bool {
        let pb = NSPasteboard.general

        // 1) A copied image file (e.g. from Finder) — use the file loader for full EXIF/orientation.
        if let urls = pb.readObjects(
                forClasses: [NSURL.self],
                options: [.urlReadingContentsConformToTypes: [UTType.image.identifier]]
            ) as? [URL], let url = urls.first {
            loadImage(from: url, into: model)
            return true
        }

        // 2) Raw image data (screenshot, copied from a browser). Decode via CGImageSource so any
        //    embedded metadata/orientation is read, matching the file path.
        for utType in [UTType.png, UTType.tiff, UTType.jpeg] {
            if let data = pb.data(forType: NSPasteboard.PasteboardType(utType.identifier)),
               let src  = CGImageSourceCreateWithData(data as CFData, nil),
               let cg   = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                let meta = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]) ?? [:]
                model.loadImage(cg, metadata: meta)
                return true
            }
        }

        // 3) Fall back to NSImage's pasteboard reading (handles representations the above miss).
        if let images = pb.readObjects(forClasses: [NSImage.self]) as? [NSImage],
           let cg = images.first?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            model.loadImage(cg)
            return true
        }

        return false
    }
}
