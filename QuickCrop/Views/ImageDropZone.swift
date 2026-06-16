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
        .onDrop(of: [.fileURL, .image], isTargeted: $isTargeted, perform: handleDrop)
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
            Button("Open Image…", action: openPanel)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                Task { @MainActor in loadImage(from: url) }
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

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .jpeg, .png, .tiff, .gif,
                                     UTType(filenameExtension: "heic") ?? .image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadImage(from: url)
    }

    @MainActor
    private func loadImage(from url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        let meta = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? [:]
        model.loadImage(cgImage, metadata: meta)
    }
}
