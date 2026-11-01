import AppKit
import ServiceManagement

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    private let renamer = Renamer()
    private var item: NSStatusItem!
    private let menu = NSMenu()
    private var flashUntil = Date.distantPast

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageLeading
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu

        renamer.onChange = { [weak self] in self?.refreshIcon() }
        renamer.onRenamed = { [weak self] _ in self?.flash() }
        renamer.startWatching()
        renamer.scan()
        // If folder access hasn't been granted yet, keep trying so watching starts once it is.
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.renamer.canWatch else { return }
                self.renamer.refreshFolder()
                self.renamer.scan()
            }
        }
        refreshIcon()

        if !UserDefaults.standard.bool(forKey: "didFirstLaunch") {
            UserDefaults.standard.set(true, forKey: "didFirstLaunch")
            try? SMAppService.mainApp.register()
        }
        Task.detached(priority: .background) { Namer.prewarm() }
        // `-renameBacklogNow YES` skips the confirmation (used for testing).
        if UserDefaults.standard.bool(forKey: "renameBacklogNow") { renamer.startBacklog() }
    }

    // MARK: Icon

    private func refreshIcon() {
        guard let button = item.button else { return }
        let symbol: String
        if Date() < flashUntil { symbol = "checkmark.circle" }
        else if !renamer.canWatch { symbol = "exclamationmark.triangle" }
        else if renamer.isWorking { symbol = "camera.metering.matrix" }
        else { symbol = "camera.viewfinder" }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Screenshot Renamer")
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = renamer.paused
        if renamer.isRunningBacklog {
            let left = renamer.backlogTotal - renamer.backlogDone
            button.title = " \(left.formatted())"
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        } else {
            button.title = ""
        }
    }

    private func flash() {
        flashUntil = Date().addingTimeInterval(1.5)
        refreshIcon()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.refreshIcon() }
    }

    // MARK: Menu (rebuilt each time it opens, so it's always current)

    func menuNeedsUpdate(_ menu: NSMenu) {
        renamer.refreshFolder()
        menu.removeAllItems()

        let folderName = (renamer.folder.path as NSString).abbreviatingWithTildeInPath
        let status: String
        if !renamer.canWatch { status = "Can't read \(folderName)" }
        else if renamer.paused { status = "Paused" }
        else if renamer.isRunningBacklog { status = "Renaming older screenshots — \(renamer.backlogDone.formatted()) of \(renamer.backlogTotal.formatted())" }
        else if renamer.isWorking { status = "Renaming…" }
        else { status = "Watching \(folderName)" }
        menu.addItem(header(status))
        if !renamer.canWatch {
            menu.addItem(action("Allow Access in System Settings…", #selector(openPrivacy)))
        }
        if !Namer.modelAvailable {
            menu.addItem(header("Apple Intelligence is off — naming from text only"))
        }

        if !renamer.recent.isEmpty {
            menu.addItem(.separator())
            menu.addItem(header("Recent"))
            for record in renamer.recent.prefix(5) {
                let title = record.renamed.deletingPathExtension().lastPathComponent
                let entry = action(title, #selector(reveal(_:)))
                entry.representedObject = record.renamed
                entry.toolTip = "Was: \(record.original.lastPathComponent)\nClick to show in Finder"
                entry.image = NSImage(systemSymbolName: "photo", accessibilityDescription: nil)
                entry.isEnabled = FileManager.default.fileExists(atPath: record.renamed.path)
                menu.addItem(entry)
            }
            let undo = action("Undo Last Rename", #selector(undo), key: "z")
            undo.isEnabled = renamer.canUndo
            menu.addItem(undo)
        }

        menu.addItem(.separator())
        if renamer.isRunningBacklog {
            menu.addItem(action("Stop Renaming Older Screenshots", #selector(stopBacklog)))
        } else {
            let count = renamer.unrenamedScreenshots().count
            let backlog = action(count == 0 ? "No Older Screenshots to Rename" : "Rename \(count.formatted()) Older Screenshots…", #selector(startBacklog))
            backlog.isEnabled = count > 0
            menu.addItem(backlog)
        }
        menu.addItem(action(renamer.paused ? "Resume Watching" : "Pause Watching", #selector(togglePause), key: "p"))

        menu.addItem(.separator())
        menu.addItem(action("Open Screenshots Folder", #selector(openFolder), key: "o"))
        menu.addItem(action("Show Rename Log", #selector(openLog)))
        let login = action("Open at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(action("Quit", #selector(quit), key: "q"))
    }

    private func header(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    // MARK: Actions

    @objc private func reveal(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func undo() { renamer.undoLast() }

    @objc private func startBacklog() {
        let count = renamer.unrenamedScreenshots().count
        let minutes = max(1, count * 25 / 600) // ~2.5 s each
        let alert = NSAlert()
        alert.messageText = "Rename \(count.formatted()) older screenshots?"
        alert.informativeText = """
        Newest first, entirely on this Mac — nothing is uploaded. \
        About \(minutes < 60 ? "\(minutes) min" : String(format: "%.1f hours", Double(minutes) / 60)). \
        You can stop at any time, and every rename is recorded in the rename log.
        """
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { renamer.startBacklog() }
    }

    @objc private func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!)
    }

    @objc private func stopBacklog() { renamer.cancelBacklog() }
    @objc private func togglePause() { renamer.paused.toggle() }
    @objc private func openFolder() { NSWorkspace.shared.open(renamer.folder) }
    @objc private func openLog() {
        if !FileManager.default.fileExists(atPath: renamer.logFile.path) {
            try? "".write(to: renamer.logFile, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(renamer.logFile)
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSSound.beep()
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
