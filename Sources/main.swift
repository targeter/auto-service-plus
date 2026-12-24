import AppKit
import ApplicationServices
import ServiceManagement
import SwiftUI

final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate, ObservableObject {
    private let defaults = UserDefaults.standard
    private let hotkey = GlobalShortcut()
    private var item: NSStatusItem?
    private var window: NSWindow?
    private var recorder: Any?
    private var statusTimer: Timer?
    private var busy = false
    private var testArmed = false
    private var registered = false

    @Published var reason = "setup" {
        didSet { defaults.set(reason, forKey: "reason") }
    }
    @Published private(set) var shortcut = Shortcut.standard
    @Published var showMenu = true {
        didSet { defaults.set(showMenu, forKey: "showMenu"); updateMenu() }
    }
    @Published private(set) var recording = false
    @Published private(set) var shortcutStatus = ""
    @Published private(set) var accessibility = false
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var loginError = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        let firstLaunch = defaults.object(forKey: "didLaunch") == nil
        reason = defaults.string(forKey: "reason") ?? "setup"
        showMenu = defaults.object(forKey: "showMenu") as? Bool ?? true
        if let data = defaults.data(forKey: "shortcut"),
           let saved = try? JSONDecoder().decode(Shortcut.self, from: data) {
            shortcut = saved
        }
        hotkey.onPress = { [weak self] in self?.shortcutPressed() }
        registered = hotkey.register(shortcut)
        if !registered { shortcutStatus = "This shortcut is unavailable. Record another shortcut." }
        updateMenu()
        refreshStatus()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshStatus()
        }
        defaults.set(true, forKey: "didLaunch")
        if firstLaunch || !registered { openSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    @objc func openSettings() {
        if window == nil {
            let settings = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: self)))
            settings.title = "Auto Service+ Settings"
            settings.styleMask = [.titled, .closable, .miniaturizable]
            settings.isReleasedWhenClosed = false
            settings.delegate = self
            settings.center()
            window = settings
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        stopRecording()
    }

    func windowWillClose(_ notification: Notification) {
        stopRecording()
        testArmed = false
    }

    func recordShortcut() {
        if recording { stopRecording(); return }
        testArmed = false
        recording = true
        shortcutStatus = "Press a letter or number with Control, Option, or Command. Escape cancels."
        recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                self.stopRecording()
            } else if let value = Shortcut(event: event) {
                self.stopRecording()
                self.saveShortcut(value)
            }
            return nil
        }
    }

    private func stopRecording() {
        guard recording else { return }
        if let recorder { NSEvent.removeMonitor(recorder) }
        recorder = nil
        recording = false
        shortcutStatus = registered ? "" : "This shortcut is unavailable. Record another shortcut."
    }

    func restoreShortcut() {
        stopRecording()
        saveShortcut(.standard)
    }

    private func saveShortcut(_ value: Shortcut) {
        if registered, value.key == shortcut.key, value.modifiers == shortcut.modifiers { return }
        guard hotkey.register(value) else {
            shortcutStatus = "That shortcut could not be registered. Choose another combination."
            return
        }
        registered = true
        shortcut = value
        defaults.set(try? JSONEncoder().encode(value), forKey: "shortcut")
        shortcutStatus = ""
        updateMenu()
    }

    func testShortcut() {
        guard registered, !recording else { return }
        testArmed = true
        shortcutStatus = "Press \(shortcut.label) to test your shortcut."
    }

    private func shortcutPressed() {
        guard !recording else { return }
        if testArmed {
            testArmed = false
            shortcutStatus = "Shortcut received."
        } else {
            requestPrivileges()
        }
    }

    func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func setLogin(_ enabled: Bool) {
        loginError = ""
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = "Could not update Login Items. Move Auto Service+ to Applications and try again."
        }
        refreshStatus()
    }

    private func refreshStatus() {
        let trusted = AXIsProcessTrusted()
        if accessibility != trusted { accessibility = trusted }
        let status = SMAppService.mainApp.status
        if loginStatus != status { loginStatus = status }
    }

    private func updateMenu() {
        guard showMenu else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        if item == nil { item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength) }
        item?.button?.image = NSImage(systemSymbolName: "bolt.shield", accessibilityDescription: "Auto Service+")
        item?.button?.toolTip = "Auto Service+"
        let menu = NSMenu()
        menu.addItem(withTitle: "Request Admin Privileges", action: #selector(requestFromMenu(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Auto Service+", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        item?.menu = menu
    }

    @objc private func requestFromMenu(_ sender: NSMenuItem) {
        DispatchQueue.main.async { self.requestPrivileges() }
    }

    private func requestPrivileges() {
        guard !busy else { return }
        let value = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            openSettings()
            return
        }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let issue = Jamf.request(reason: value)
            DispatchQueue.main.async {
                if let issue {
                    let alert = NSAlert()
                    alert.messageText = "Auto Service+"
                    alert.informativeText = issue
                    alert.addButton(withTitle: "OK")
                    if !AXIsProcessTrusted() { alert.addButton(withTitle: "Open Accessibility Settings") }
                    NSApp.activate()
                    alert.window.level = .floating
                    alert.window.orderFrontRegardless()
                    if alert.runModal() == .alertSecondButtonReturn { self.openAccessibility() }
                }
                self.busy = false
            }
        }
    }
}

let app = NSApplication.shared
let controller = AppController()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
