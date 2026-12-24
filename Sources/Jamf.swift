import AppKit
import ApplicationServices

enum Jamf {
    static func request(reason: String) -> String? {
        guard let active = isAdmin() else { return "Could not check your account’s admin status." }
        if active { return nil }
        guard AXIsProcessTrusted() else {
            return "Enable Auto Service+ in Settings → Privacy & Security → Accessibility, then try again."
        }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.jamf.connect").first
        else { return "Self Service+ is not running. Open it and try again." }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.75)

        // Only interact with a window that appeared after invoking the menu.
        let existing = children(root, "AXWindows")
        switch openRequest(root) {
        case .opened:
            break
        case .disabled:
            return "Request Admin Privileges is disabled in Self Service+. If it stays disabled, contact your IT team."
        case .unavailable:
            return "Could not open Request Admin Privileges. Open the Self Service+ menu and try it there."
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 8
        repeat {
            for window in children(root, "AXWindows") where !existing.contains(where: { CFEqual($0, window) }) {
                if let result = handleReason(window, reason: reason) {
                    return result ? nil : "Review and confirm the request in Self Service+."
                }
            }
            Thread.sleep(forTimeInterval: 0.15)
        } while ProcessInfo.processInfo.systemUptime < deadline
        return "The reason prompt could not be recognized. Check Self Service+."
    }

    private enum RequestResult {
        case opened, disabled, unavailable
    }

    private static func openRequest(_ root: AXUIElement) -> RequestResult {
        guard let value = attribute(root, "AXExtrasMenuBar"), CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return .unavailable }
        let bar = value as! AXUIElement
        let icons = children(bar).filter { string($0, "AXRole") == "AXMenuBarItem" }
        guard icons.count == 1, let icon = icons.first else { return .unavailable }
        let initiallyEmpty = children(icon).isEmpty
        if initiallyEmpty { press(icon) }

        var lastMenu: AXUIElement?
        var result: RequestResult = .unavailable
        let deadline = ProcessInfo.processInfo.systemUptime + 1.6
        repeat {
            if let menu = children(icon).first(where: { string($0, "AXRole") == "AXMenu" }) {
                lastMenu = menu
                let matches = children(menu).filter {
                    string($0, "AXRole") == "AXMenuItem" &&
                    requestTitles.contains(string($0, "AXTitle").lowercased())
                }
                result = .unavailable
                if matches.count == 1, let target = matches.first, children(target).isEmpty,
                   let isEnabled = attribute(target, "AXEnabled") as? Bool {
                    if isEnabled { return press(target) ? .opened : .unavailable }
                    // The item can be present before Jamf enables it.
                    result = .disabled
                }
            }
            Thread.sleep(forTimeInterval: 0.08)
        } while ProcessInfo.processInfo.systemUptime < deadline
        if initiallyEmpty, let lastMenu {
            AXUIElementPerformAction(lastMenu, "AXCancel" as CFString)
        }
        return result
    }

    private static let requestTitles = ["request admin privileges", "request admin privileges…",
                                        "request admin privileges..."]

    private static func handleReason(_ window: AXUIElement, reason: String) -> Bool? {
        let nodes = descendants(window)
        let fields = nodes.filter { ["AXTextField", "AXTextArea"].contains(string($0, "AXRole")) }
        guard fields.count == 1, let field = fields.first, string(field, "AXSubrole") != "AXSecureTextField",
              nodes.contains(where: { node in
                  ["AXTitle", "AXDescription", "AXPlaceholderValue", "AXValue"].contains { key in
                      let text = string(node, key).lowercased()
                      return text.contains("enter reason") || text.contains("input the reason")
                  }
              }) else { return nil }
        guard let original = attribute(field, "AXValue") as? String, original.isEmpty,
              AXUIElementSetAttributeValue(field, "AXValue" as CFString, reason as CFString) == .success
        else { return false }

        for _ in 0..<8 {
            let buttons = descendants(window).filter {
                string($0, "AXRole") == "AXButton" &&
                ["Submit", "Continue", "OK", "Request Admin Privileges"].contains(string($0, "AXTitle"))
            }
            if string(field, "AXValue") == reason, buttons.count == 1,
               let button = buttons.first, enabled(button) {
                return press(button)
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    private static func isAdmin() -> Bool? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/id")
        process.arguments = ["-Gn", NSUserName()]
        let output = Pipe()
        process.standardOutput = output
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isWhitespace).contains("admin")
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func children(_ element: AXUIElement, _ key: String = "AXChildren") -> [AXUIElement] {
        attribute(element, key) as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ key: String) -> String {
        (attribute(element, key) as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func descendants(_ element: AXUIElement, depth: Int = 0) -> [AXUIElement] {
        guard depth < 10 else { return [] }
        return [element] + children(element).flatMap { descendants($0, depth: depth + 1) }
    }

    private static func enabled(_ element: AXUIElement) -> Bool {
        attribute(element, "AXEnabled") as? Bool == true
    }

    @discardableResult
    private static func press(_ element: AXUIElement) -> Bool {
        let status = AXUIElementPerformAction(element, "AXPress" as CFString)
        return status == .success || status == .cannotComplete
    }
}
