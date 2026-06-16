import AppKit
import Foundation

// NSFilePromiseProvider delegate — writes encoded image data to a temp URL on drag completion.
final class DragOutProvider: NSObject, NSFilePromiseProviderDelegate {

    private let data: Data
    private let format: ExportFormat
    private let queue = OperationQueue()

    init(data: Data, format: ExportFormat) {
        self.data   = data
        self.format = format
    }

    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider,
        fileNameForType fileType: String
    ) -> String {
        "image.\(format.fileExtension)"
    }

    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider,
        writePromiseTo url: URL,
        completionHandler: @escaping (Error?) -> Void
    ) {
        do {
            try data.write(to: url, options: .atomic)
            completionHandler(nil)
        } catch {
            completionHandler(error)
        }
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
        queue
    }
}
