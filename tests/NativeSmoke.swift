import AppKit
import QuickLookUI

@main
final class NativeSmoke: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var checks: [(String, URL, Bool)] = []
    private var temporaryDirectory: URL!
    private var failures = 0

    static func main() {
        let app = NSApplication.shared
        let delegate = NativeSmoke()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            temporaryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
            let malformed = temporaryDirectory.appendingPathComponent("malformed.bpmn")
            try Data("not xml".utf8).write(to: malformed)
            let oversized = temporaryDirectory.appendingPathComponent("oversized.bpmn")
            try Data(repeating: 32, count: 20 * 1024 * 1024 + 1).write(to: oversized)
            let invalidEncoding = temporaryDirectory.appendingPathComponent("encoding.bpmn")
            try Data([0xff, 0xfe, 0xff]).write(to: invalidEncoding)
            checks = [
                ("valid Quick Look preview", URL(fileURLWithPath: CommandLine.arguments[1]), true),
                ("malformed XML", malformed, false),
                ("size limit", oversized, false),
                ("UTF-8 validation", invalidEncoding, false),
                ("missing file", temporaryDirectory.appendingPathComponent("missing.bpmn"), false)
            ]
            for path in CommandLine.arguments.dropFirst(2) {
                checks.append(("external fixture: \(URL(fileURLWithPath: path).lastPathComponent)", URL(fileURLWithPath: path), true))
            }
            next()
        } catch { print("FAIL: \(error)"); exit(1) }
    }

    private func next() {
        guard !checks.isEmpty else {
            try? FileManager.default.removeItem(at: temporaryDirectory)
            print("Native Quick Look controller checks complete: \(failures) failures.")
            exit(failures == 0 ? 0 : 1)
        }
        let (name, url, shouldSucceed) = checks.removeFirst()
        window?.close()
        let controller = PreviewViewController()
        window = NSWindow(contentViewController: controller)
        window.setContentSize(NSSize(width: 960, height: 640))
        window.orderFront(nil)
        // Exercise the actual extension entry point and asynchronous render completion.
        controller.preparePreviewOfFile(at: url) { error in
            let passed = (error == nil) == shouldSucceed
            print("\(passed ? "PASS" : "FAIL"): \(name)\(error.map { " (\($0.localizedDescription))" } ?? "")")
            fflush(stdout)
            if !passed { self.failures += 1 }
            DispatchQueue.main.async { self.next() }
        }
    }
}
