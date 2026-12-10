import AppKit
import WebKit

enum DiagramError: LocalizedError {
    case tooLarge, invalidEncoding, missingResources, renderer(String), timedOut

    var errorDescription: String? {
        switch self {
        case .tooLarge: return "This file exceeds the 20 MiB preview limit."
        case .invalidEncoding: return "The BPMN file must be UTF-8 encoded."
        case .missingResources: return "The bundled BPMN viewer could not be found. Rebuild with npm run build."
        case .renderer(let message): return message
        case .timedOut: return "The BPMN renderer did not respond within 20 seconds."
        }
    }
}

// WKUserContentController retains its message handler; use a weak forwarding object.
private final class ViewerMessageHandler: NSObject, WKScriptMessageHandler {
    weak var owner: DiagramViewController?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.receive(message)
    }
}

class DiagramViewController: NSViewController, WKNavigationDelegate {
    private var webView: WKWebView!
    private var ready = false
    private var pending: (xml: String, name: String, id: UUID)?
    private var completion: ((Error?) -> Void)?
    private var timeout: DispatchWorkItem?
    private var resourceDirectory: URL?
    private var requestID = UUID()
    var openExternalURL: ((URL) -> Void)?

    override func loadView() {
        let handler = ViewerMessageHandler()
        handler.owner = self
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(handler, name: "viewer")
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 960, height: 640), configuration: configuration)
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        view = webView

        guard let directory = Bundle(for: type(of: self)).resourceURL?.appendingPathComponent("Viewer"),
              FileManager.default.fileExists(atPath: directory.appendingPathComponent("index.html").path) else {
            return
        }
        resourceDirectory = directory
        webView.loadFileURL(directory.appendingPathComponent("index.html"), allowingReadAccessTo: directory)
    }

    func loadDiagram(at url: URL, completionHandler: @escaping (Error?) -> Void) {
        _ = view
        pending = nil
        finish(DiagramError.renderer("Preview superseded by another file."))
        let currentRequest = UUID()
        requestID = currentRequest
        completion = completionHandler
        guard resourceDirectory != nil else {
            finish(DiagramError.missingResources)
            return
        }

        let work = DispatchWorkItem { [weak self] in
            guard self?.requestID == currentRequest else { return }
            self?.finish(DiagramError.timedOut)
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: work)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let result = Result { () throws -> String in
                // Bound the actual read, rather than relying on file metadata that can change.
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let limit = 20 * 1024 * 1024
                let data = try handle.read(upToCount: limit + 1) ?? Data()
                guard data.count <= limit else { throw DiagramError.tooLarge }
                guard let xml = String(data: data, encoding: .utf8) else { throw DiagramError.invalidEncoding }
                return xml
            }
            DispatchQueue.main.async {
                guard let self, self.requestID == currentRequest, self.completion != nil else { return }
                switch result {
                case .success(let xml):
                    self.pending = (xml, url.lastPathComponent, currentRequest)
                    self.renderIfReady()
                case .failure(let error):
                    self.finish(error)
                }
            }
        }
    }

    private func renderIfReady() {
        guard ready, let document = pending else { return }
        pending = nil
        // Arguments cross the WebKit bridge as data, never as interpolated JavaScript.
        webView.callAsyncJavaScript(
            "await window.bpmnPreview.load(xml, filename, requestID)",
            arguments: ["xml": document.xml, "filename": document.name, "requestID": document.id.uuidString],
            in: nil,
            in: .page
        ) { [weak self] result in
            guard self?.requestID == document.id else { return }
            if case .failure(let error) = result { self?.finish(error) }
        }
    }

    fileprivate func receive(_ message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let payload = message.body as? [String: Any],
              let type = payload["type"] as? String else { return }
        switch type {
        case "ready":
            ready = true
            renderIfReady()
        case "rendered", "error":
            guard payload["requestID"] as? String == requestID.uuidString else { return }
            if type == "rendered" { finish(nil) }
            else { finish(DiagramError.renderer(payload["message"] as? String ?? "Invalid BPMN diagram.")) }
        default: break
        }
    }

    private func finish(_ error: Error?) {
        timeout?.cancel()
        timeout = nil
        pending = nil
        let callback = completion
        completion = nil
        if let error, callback != nil, ready {
            webView.callAsyncJavaScript(
                "await window.bpmnPreview.showError(message)",
                arguments: ["message": error.localizedDescription],
                in: nil,
                in: .page,
                completionHandler: nil
            )
        }
        callback?(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        ready = false
        finish(DiagramError.renderer("The diagram renderer stopped. Close and reopen the file to try again."))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if url.isFileURL, let directory = resourceDirectory,
           url.standardizedFileURL.path.hasPrefix(directory.standardizedFileURL.path + "/") {
            decisionHandler(.allow)
        } else {
            if navigationAction.navigationType == .linkActivated,
               ["http", "https"].contains(url.scheme ?? ""), url.host == "bpmn.io" {
                // Leave bpmn-js's original watermark unchanged; upgrade its destination when opening externally.
                openExternalURL?(URL(string: "https://bpmn.io")!)
            }
            decisionHandler(.cancel)
        }
    }
}
