import Foundation
import os

/// Our replacement for upstream's `Shared/OpenUULogger.swift`, with the calls that the compiled upstream files use.
/// Upstream writes ~/Library/Logs/OpenUU/openuu.log, the file of an installed OpenUU. This one uses the system log:
/// `log stream --predicate 'subsystem == "app.bismon.windowhost"' --level debug`
/// Our own HOST lines and all warnings also go to the file that the panel opens (LogFile.swift).
final class OpenUULogger: Sendable {
    static let shared = OpenUULogger()

    func debug(_ category: String, _ message: String) { write(.debug, category, message) }
    func info(_ category: String, _ message: String) { write(.info, category, message) }
    func warn(_ category: String, _ message: String) { write(.default, category, message) }
    func error(_ category: String, _ message: String) { write(.error, category, message) }

    private func write(_ level: OSLogType, _ category: String, _ message: String) {
        let logger = Logger(subsystem: AppIdentity.bundleID, category: category)
        // Upstream puts file names in DRAG lines and window titles in lines with "title=". They stay hidden.
        if category == "DRAG" || message.contains("title=") {
            logger.log(level: level, "\(message, privacy: .private)")
        } else {
            logger.log(level: level, "\(message, privacy: .public)")
            let isWarning = level == .default || level == .error
            if isWarning || (category == "HOST" && level == .info) { LogFile.shared.write("[\(category)] \(message)") }
        }
    }
}
