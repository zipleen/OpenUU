import Foundation

/// All text of the menu bar panel.
enum UIText {
    static let sharing = "Share windows of this Mac"
    static let off = "Off"
    static let working = "Please wait…"
    static let waiting = "Ready. No device is connected."
    static let address = "Address"
    static let noAddress = "No local network"
    static let port = "Port"
    static let portHint = "1024 to 65535. Press Return to change it."
    static let password = "Password"
    static let show = "Show"
    static let hide = "Hide"
    static let newPassword = "New Password"
    static let newPasswordHint = "A new password disconnects the device. Trusted devices connect without a password."
    static let disconnect = "Disconnect"
    static let trustedDevices = "Trusted devices"
    static let noTrustedDevices = "A device is trusted after its first login."
    static let askForNewDevices = "Ask before a new device connects"
    static let askForNewDevicesHint = "If off, the password is enough."
    static let allow = "Allow"
    static let deny = "Don't Allow"
    static let allowHint = "It knows the password. If you allow it, it is trusted from now on."

    static let allowedNetworks = "Allowed networks"
    static let allowedNetworksHint = "One on each line, for example 192.168.3.0/24. Public networks are never allowed."
    static let save = "Save"
    static let reset = "Reset"
    static let edit = "Edit"
    static let cancel = "Cancel"
    static let noNetworks = "Enter at least one network."

    static let recentLogins = "Recent logins"
    static let noRecentLogins = "No device tried to connect."
    static let openLog = "Open Log"
    static let clear = "Clear"
    static let remove = "Remove"
    static let hideWindows = "Hide shared windows on this Mac"
    static let hideWindowsHint = "Moves them to a display that does not exist. They come back when sharing ends."
    static let shareClipboard = "Share the clipboard"
    static let shareSound = "Send sound"
    static let muteMac = "Mute this Mac during a session"
    static let sendNotifications = "Send notifications"
    static let options = "Options"
    static let openAtLogin = "Open at login"
    static let approveLogin = "Allow it in System Settings, General, Login Items."
    static let quit = "Quit"

    static let permissions = "Permissions"
    static let screenRecording = "Screen Recording"
    static let screenRecordingHint = "To send the windows."
    static let accessibility = "Accessibility"
    static let accessibilityHint = "For mouse and keyboard, and to move windows."
    static let openSettings = "Open Settings"
    static let checkAgain = "Check Again"
    static let permissionHint = "If a permission is on but not found here, quit the app and open it again."

    static let needPermissions = "Sharing starts when both permissions are on."
    static let notStarted = "Sharing did not start. Another app can be using this port."
    static let keychainFailed = "The password can not be read from or saved in the Keychain. Try New Password."
    static let wrongPassword = "A device used a wrong password."
    static let tooManyTries = "A device is blocked for a while: too many wrong passwords."
    static let notLocal = "A device was refused because its network is not in Allowed networks."
    static let hidingFailed = "The windows can not be hidden on this Mac. They are shared in place."
    static let loginItemFailed = "Open at login did not change."

    static func allowQuestion(_ name: String) -> String { "Allow “\(name.isEmpty ? "Unknown device" : name)” to connect?" }
    static func notANetwork(_ text: String) -> String { "“\(text)” is not a network." }
    static func notInternal(_ text: String) -> String { "“\(text)” is not an internal network." }

    static func login(_ result: LoginResult) -> String {
        switch result {
        case .connected: "Connected"
        case .approved: "Allowed"
        case .denied: "Not allowed"
        case .noAnswer: "Left before an answer"
        case .busy: "Refused: another device was waiting"
        case .wrongPassword: "Wrong password"
        case .blocked: "Blocked: too many wrong passwords"
        case .otherNetwork: "Refused: not in Allowed networks"
        case .publicNetwork: "Refused: public address"
        }
    }

    static func connected(_ name: String) -> String { "Connected: \(name)" }
}
