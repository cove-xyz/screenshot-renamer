import AppKit
import Foundation

/// One rename, as recorded in the log.
struct RenameRecord {
    let date: Date
    let original: URL
    let renamed: URL
}

/// Watches the screenshot folder, queues new screenshots, renames them one at a time,
/// and keeps a plain-text log so every rename can be undone.
@MainActor
final class Renamer {
    var onChange: () -> Void = {}
    var onRenamed: (RenameRecord) -> Void = { _ in }

    private(set) var folder: URL
    private(set) var queue: [(url: URL, appHint: String?)] = []
    private(set) var isWorking = false
    private(set) var recent: [RenameRecord] = []
    private(set) var backlogTotal = 0
    private(set) var backlogDone = 0
    var paused = false { didSet { if !paused { scan() }; onChange() } }

    private var source: DispatchSourceFileSystemObject?
    private var seen = Set<String>()
    private var backlogPaths = Set<String>()
    /// Screenshots already in the folder when watching began; anything else is new.
    private var baseline = Set<String>()
    private let supportDir: URL
    private let logURL: URL
    private let skippedURL: URL
    private var skipped = Set<String>()

    var isRunningBacklog: Bool { backlogTotal > 0 }
    /// False when macOS hasn't granted access to the folder (Desktop and Documents are protected).
    var canWatch: Bool { source != nil }

    init() {
        supportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Screenshot Renamer", isDirectory: true)
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        logURL = supportDir.appendingPathComponent("renames.log")
        skippedURL = supportDir.appendingPathComponent("skipped.txt")
        folder = Renamer.screenshotFolder()
        skipped = Set((try? String(contentsOf: skippedURL, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? [])
        recent = Array(readLog().suffix(8).reversed())
    }

    // MARK: Folder

    /// Wherever macOS is saving screenshots (Screenshot app → Options → Save to).
    /// `defaults write xyz.cove.screenshot-renamer folder <path>` overrides it.
    static func screenshotFolder() -> URL {
        let path = UserDefaults.standard.string(forKey: "folder")
            ?? UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
            ?? "~/Desktop"
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue { return url }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    /// Re-reads the macOS setting and re-points the watcher if it moved.
    func refreshFolder() {
        let current = Renamer.screenshotFolder()
        if current.path != folder.path || source == nil {
            folder = current
            startWatching()
        }
    }

    /// Opening a protected folder (Desktop, Documents) blocks until the user answers macOS's
    /// access prompt, so the first open happens off the main thread.
    func startWatching() {
        source?.cancel()
        source = nil
        let path = folder.path
        Renamer.openInBackground(path) { [weak self] fd, err in
            self?.attach(fd: fd, path: path, err: err)
        }
    }

    nonisolated private static func openInBackground(_ path: String, then done: @escaping @MainActor (Int32, Int32) -> Void) {
        Thread.detachNewThread {
            let fd = open(path, O_EVTONLY)
            let err = errno
            DispatchQueue.main.async { MainActor.assumeIsolated { done(fd, err) } }
        }
    }

    private func attach(fd: Int32, path: String, err: Int32) {
        guard fd >= 0 else {
            NSLog("Screenshot Renamer: can't open \(path): \(String(cString: strerror(err)))")
            onChange()
            return
        }
        guard path == folder.path else { close(fd); return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
        src.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.scan() } }
        src.setCancelHandler { close(fd) }
        source = src
        baseline = Set(unrenamedScreenshots().map(\.path))
        src.resume()
        onChange()
    }

    // MARK: Detecting screenshots

    /// macOS names them "Screenshot 2026-10-31 at 9.14.02 AM.png" (with a narrow no-break space before AM).
    static func isUnrenamedScreenshot(_ name: String) -> Bool {
        guard name.hasPrefix("Screenshot ") || name.hasPrefix("Screen Shot ") else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        return ["png", "jpg", "jpeg", "heic", "tiff"].contains(ext)
    }

    func unrenamedScreenshots() -> [URL] {
        guard source != nil else { return [] } // listing before access is granted would block
        let keys: [URLResourceKey] = [.creationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return urls.filter { Renamer.isUnrenamedScreenshot($0.lastPathComponent) && !skipped.contains($0.path) }
            .sorted { created($0) > created($1) }
    }

    private func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }

    /// Picks up screenshots that appeared since watching began. Older ones belong to the backlog.
    func scan() {
        guard !paused else { return }
        let hint = Renamer.frontmostAppName()
        for url in unrenamedScreenshots() where !baseline.contains(url.path) {
            guard !seen.contains(url.path) else { continue }
            seen.insert(url.path)
            queue.append((url, hint))
        }
        process()
    }

    /// The app the screenshot was probably taken of — a hint for the namer, never trusted blindly.
    static func frontmostAppName() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != Bundle.main.bundleIdentifier,
              !["com.apple.loginwindow", "com.apple.screencaptureui", "com.apple.Screenshot", "com.apple.dock"].contains(app.bundleIdentifier ?? "")
        else { return nil }
        return app.localizedName
    }

    // MARK: Backlog

    func startBacklog() {
        let files = unrenamedScreenshots().filter { !seen.contains($0.path) }
        guard !files.isEmpty else { return }
        backlogTotal = files.count
        backlogDone = 0
        for url in files {
            seen.insert(url.path)
            backlogPaths.insert(url.path)
            queue.append((url, nil))
        }
        onChange()
        process()
    }

    func cancelBacklog() {
        queue.removeAll { backlogPaths.contains($0.url.path) }
        seen.subtract(backlogPaths)
        backlogPaths.removeAll()
        backlogTotal = 0
        onChange()
    }

    // MARK: Renaming

    private func process() {
        guard !isWorking, !queue.isEmpty else { onChange(); return }
        isWorking = true
        onChange()
        let job = queue.removeFirst()
        Task {
            await waitUntilWritten(job.url)
            if FileManager.default.fileExists(atPath: job.url.path) {
                if let words = await Namer.suggest(for: job.url, appHint: job.appHint) {
                    rename(job.url, to: words)
                } else {
                    markSkipped(job.url)
                }
            }
            if backlogPaths.remove(job.url.path) != nil {
                backlogDone += 1
                if backlogPaths.isEmpty { backlogTotal = 0 }
            }
            isWorking = false
            process()
        }
    }

    /// Screenshots land in pieces; wait until the size stops changing.
    private func waitUntilWritten(_ url: URL) async {
        var last: Int = -1
        for _ in 0..<20 {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
            if size > 0 && size == last { return }
            last = size
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    private func rename(_ url: URL, to words: String) {
        let base = Namer.slug(words)
        guard !base.isEmpty else { return markSkipped(url) }
        let stem = "\(base)-\(Renamer.captureDay(url))"
        let ext = url.pathExtension.lowercased()
        var target = url.deletingLastPathComponent().appendingPathComponent("\(stem).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = url.deletingLastPathComponent().appendingPathComponent("\(stem)-\(n).\(ext)")
            n += 1
        }
        do {
            try FileManager.default.moveItem(at: url, to: target)
            let record = RenameRecord(date: Date(), original: url, renamed: target)
            appendLog(record)
            recent.insert(record, at: 0)
            recent = Array(recent.prefix(8))
            onRenamed(record)
        } catch {
            NSLog("Screenshot Renamer: rename failed: \(error)")
        }
    }

    /// The day the screenshot was taken, from its name or file date — not today.
    static func captureDay(_ url: URL) -> String {
        let name = url.lastPathComponent
        if let range = name.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) {
            return String(name[range])
        }
        let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func markSkipped(_ url: URL) {
        skipped.insert(url.path)
        try? skipped.sorted().joined(separator: "\n").write(to: skippedURL, atomically: true, encoding: .utf8)
    }

    // MARK: Log + undo

    private static let stamp: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private func appendLog(_ r: RenameRecord) {
        let line = "\(Renamer.stamp.string(from: r.date))\t\(r.original.path)\t\(r.renamed.path)\n"
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: logURL, atomically: true, encoding: .utf8)
        }
    }

    private func readLog() -> [RenameRecord] {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3, let date = Renamer.stamp.date(from: parts[0]) else { return nil }
            return RenameRecord(date: date, original: URL(fileURLWithPath: parts[1]), renamed: URL(fileURLWithPath: parts[2]))
        }
    }

    var canUndo: Bool {
        guard let last = recent.first else { return false }
        return FileManager.default.fileExists(atPath: last.renamed.path)
            && !FileManager.default.fileExists(atPath: last.original.path)
    }

    func undoLast() {
        guard canUndo, let last = recent.first else { return }
        do {
            try FileManager.default.moveItem(at: last.renamed, to: last.original)
            markSkipped(last.original) // don't immediately rename it again
            seen.insert(last.original.path)
            rewriteLog(dropping: last)
            recent.removeFirst()
            onChange()
        } catch {
            NSSound.beep()
        }
    }

    private func rewriteLog(dropping record: RenameRecord) {
        var all = readLog()
        if let i = all.lastIndex(where: { $0.renamed.path == record.renamed.path }) { all.remove(at: i) }
        let text = all.map { "\(Renamer.stamp.string(from: $0.date))\t\($0.original.path)\t\($0.renamed.path)\n" }.joined()
        try? text.write(to: logURL, atomically: true, encoding: .utf8)
    }

    var logFile: URL { logURL }
}
