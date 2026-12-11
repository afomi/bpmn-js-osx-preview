import AppKit
import UniformTypeIdentifiers

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windows: [NSWindowController] = []
    private var smokeTest = false
    // The empty window shown when the app starts without a file; the first file opened takes it over.
    private weak var emptyViewer: DiagramViewController?

    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        let arguments = ProcessInfo.processInfo.arguments
        if let position = arguments.firstIndex(of: "--smoke-test"), arguments.count > position + 1 {
            smokeTest = true
            openFile(URL(fileURLWithPath: arguments[position + 1]))
            return
        }
        if windows.isEmpty { emptyViewer = showWindow() }
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        filenames.forEach { openFile(URL(fileURLWithPath: $0)) }
        sender.reply(toOpenOrPrint: .success)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { emptyViewer = showWindow() }
        return true
    }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bpmn") ?? .xml]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { panel.urls.forEach(openFile) }
    }

    @discardableResult
    private func showWindow() -> DiagramViewController {
        windows.removeAll { $0.window?.isVisible == false }
        let viewer = DiagramViewController()
        viewer.openExternalURL = { NSWorkspace.shared.open($0) }
        let window = NSWindow(contentViewController: viewer)
        window.title = "BPMN Preview — File → Open… to choose a diagram"
        window.setContentSize(NSSize(width: 1000, height: 700))
        window.minSize = NSSize(width: 480, height: 320)
        window.styleMask.insert([.resizable, .miniaturizable])
        window.center()
        let controller = NSWindowController(window: window)
        windows.append(controller)
        controller.showWindow(nil)
        return viewer
    }

    private func openFile(_ url: URL) {
        let viewer: DiagramViewController
        if let empty = emptyViewer, empty.view.window?.isVisible == true {
            viewer = empty
        } else {
            viewer = showWindow()
        }
        emptyViewer = nil
        viewer.view.window?.title = url.lastPathComponent
        viewer.view.window?.representedURL = url
        viewer.loadDiagram(at: url) { [weak self] error in
            if self?.smokeTest == true {
                let message = error.map { "FAIL: \($0.localizedDescription)" } ?? "PASS: native WebKit rendered BPMN"
                print(message)
                fflush(stdout)
                exit(error == nil ? 0 : 1)
            }
            if let error {
                let alert = NSAlert(error: error)
                if let window = viewer.view.window { alert.beginSheetModal(for: window) }
            }
        }
    }

    private func configureMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About BPMN Preview", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit BPMN Preview", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let fileItem = NSMenuItem()
        menu.addItem(fileItem)
        let fileMenu = NSMenu(title: "File")
        let openItem = fileMenu.addItem(withTitle: "Open…", action: #selector(chooseFile), keyEquivalent: "o")
        openItem.target = self
        fileMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu
        NSApp.mainMenu = menu
    }
}
