import Foundation

/// Our replacement for upstream's `Shared/Localization.swift`, which needs seven language files and reads the settings
/// of an installed OpenUU. It has only the keys of the upstream files that we compile. English only. A client sees the
/// `device.` and `notif.` texts. A key that is missing after an update of upstream shows as the key itself.
/// Typed text, file names and window titles are left out on purpose.
enum L10n {
    static func t(_ key: String) -> String { strings[key] ?? key }

    static func f(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: t(key), arguments: arguments)
    }

    private static let strings: [String: String] = [
        "device.full_desktop_a11y": "Full Desktop",
        "device.full_desktop_name": "Full Desktop (%@)",
        "device.remote_desktop_title": "Remote Desktop - %@",
        "device.remote_window": "Remote Window",
        "log.clipboard_synced_files": "Clipboard: files received",
        "log.clipboard_synced_image": "Clipboard: image received (%d KB)",
        "log.clipboard_synced_text": "Clipboard: text received (%d characters)",
        "log.host_desktop_failed": "The full desktop can not be shared: %@",
        "log.host_desktop_started": "Sharing the full desktop (%d×%d)",
        "log.host_desktop_stopped": "The full desktop is no longer shared",
        "log.host_no_main_display": "No display to share",
        "log.host_window_started": "Sharing a window of %@",
        "log.input_closed_cmdw": "Closed a window with Command-W (%u)",
        "log.input_closed_preview_esc": "Closed a preview with Escape (%u)",
        "log.input_closed_preview_safe": "Closed a preview with Escape (%u)",
        "log.input_closed_win": "Closed a window (%u)",
        "log.input_injected_click": "Click",
        "log.input_injected_text": "Text typed",
        "log.input_no_ax": "Input needs the Accessibility permission",
        "log.input_pasted_files": "Files pasted",
        "log.input_window_missing": "Input for a window that does not exist (%u)",
        "notif.new_message": "New message",
        "notif.new_message_unread": "New message (%@ unread)",
        "power.assertion_reason": "\(AppIdentity.name) is on",
        "quality.auto": "Auto",
        "quality.auto.detail": "Follows the network",
        "quality.balanced": "Balanced",
        "quality.balanced.detail": "1080p, 45 frames per second",
        "quality.high": "Original",
        "quality.high.detail": "Up to 2560 pixels, 60 frames per second",
        "quality.locked": "Locked Original",
        "quality.locked.detail": "The size stays the same on a slow network",
        "quality.low": "Fast",
        "quality.low.detail": "540p, 24 frames per second",
        "quality.smooth": "Smooth",
        "quality.smooth.detail": "720p, 30 frames per second",
        "tier.direct_fmt": "%@ Direct",
        "tier.lan": "Local network",
        "tier.relay_fmt": "%@ Relay",
        "tier.ts_pending": "Checking",
        "tier.wan_direct": "Direct",
        "tier.wan_relay": "Relay",
    ]
}
