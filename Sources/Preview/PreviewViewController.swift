import AppKit
import QuickLookUI

@objc(PreviewViewController)
final class PreviewViewController: DiagramViewController, QLPreviewingController {
    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        preferredContentSize = NSSize(width: 960, height: 640)
        loadDiagram(at: url, completionHandler: handler)
    }
}
