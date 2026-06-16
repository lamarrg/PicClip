import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
enum SavePanelHandler {

    static func save(data: Data, format: ExportFormat) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [contentType(for: format)]
        panel.nameFieldStringValue = "image.\(format.fileExtension)"
        panel.isExtensionHidden = false

        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    private static func contentType(for format: ExportFormat) -> UTType {
        switch format {
        case .jpeg: return .jpeg
        case .png:  return .png
        case .tiff: return .tiff
        case .gif:  return .gif
        case .webp: return .webP
        }
    }
}
