import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Remembers where windows were before they went to the virtual display. Upstream keeps that only in memory, so a crash
/// loses it, and it always puts windows back on the main display. The file has numbers and bundle ids, no titles.
@MainActor
final class WindowLedger {
    private struct Entry: Codable, Equatable {
        var pid: Int32
        var bundleID: String
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        var isMoved: Bool

        var frame: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    }

    private var entries: [UInt32: Entry] = [:]
    private var savedEntries: [UInt32: Entry] = [:]
    private var timer: Timer?
    private var displayID: CGDirectDisplayID = 0

    var isRecording: Bool { timer != nil }

    /// Call it when the virtual display exists, before upstream moves a window.
    func begin(displayID: CGDirectDisplayID) {
        self.displayID = displayID
        record()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.record() }
        }
    }

    /// Saves the place of each window that is on a real display, and marks the ones on the virtual display.
    func record() {
        guard displayID != 0 else { return }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return }
        let virtualBounds = CGDisplayBounds(displayID)
        let ownPID = ProcessInfo.processInfo.processIdentifier
        for info in list {
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let id = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid != ownPID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width >= 100, frame.height >= 80 else { continue }
            if virtualBounds.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                // A window that opened on the virtual display has no old place.
                entries[id]?.isMoved = true
            } else {
                let bundleID = entries[id]?.bundleID
                    ?? NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
                entries[id] = Entry(
                    pid: pid, bundleID: bundleID,
                    x: frame.minX, y: frame.minY, width: frame.width, height: frame.height, isMoved: false
                )
            }
        }
        save()
    }

    /// Call it after upstream removed the virtual display and did its own restore.
    func finish() {
        timer?.invalidate()
        timer = nil
        displayID = 0
        restore(entries)
        entries = [:]
        savedEntries = [:]
        try? FileManager.default.removeItem(at: AppPaths.movedWindows)
    }

    /// At launch: puts back the windows of a run that did not end well. Needs Accessibility; until then the file stays.
    func recoverAfterCrash() {
        guard !isRecording, AXIsProcessTrusted(),
              let data = try? Data(contentsOf: AppPaths.movedWindows) else { return }
        if let left = try? JSONDecoder().decode([UInt32: Entry].self, from: data) {
            restore(left)
            OpenUULogger.shared.info("WINDOWS", "recovered after an unexpected end, entries=\(left.count)")
        }
        try? FileManager.default.removeItem(at: AppPaths.movedWindows)
    }

    private func restore(_ list: [UInt32: Entry]) {
        let displays = VirtualDisplayManager.physicalDisplayBounds(excluding: 0)
        for (id, entry) in list where entry.isMoved {
            // Ids are used again after a restart of the Mac: the window must still belong to the same app.
            guard NSRunningApplication(processIdentifier: entry.pid)?.bundleIdentifier ?? "" == entry.bundleID,
                  let window = AXWindowLookup.find(pid: entry.pid, windowID: id, frame: nil),
                  !AXWindowLookup.isFullScreen(window),
                  displays.contains(where: { $0.intersects(entry.frame) }) else { continue }
            AXWindowLookup.setSize(window, entry.frame.size)
            AXWindowLookup.setPosition(window, entry.frame.origin)
            AXWindowLookup.setSize(window, entry.frame.size)
        }
    }

    private func save() {
        guard entries != savedEntries, let data = try? JSONEncoder().encode(entries) else { return }
        do {
            try data.write(to: AppPaths.movedWindows, options: .atomic)
            savedEntries = entries
        } catch {
            OpenUULogger.shared.warn("WINDOWS", "the list of moved windows was not saved")
        }
    }
}
