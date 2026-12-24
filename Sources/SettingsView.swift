import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppController

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image(systemName: "bolt.shield.fill")
                    .font(.system(size: 27, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 52, height: 52)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Auto Service+").font(.title2.weight(.semibold))
                    Text("Request temporary admin privileges through Self Service+.")
                        .foregroundStyle(.secondary)
                }
            }

            Form {
                Section("Request") {
                    TextField("Request reason", text: $model.reason)
                    if model.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Enter a reason to enable requests.").foregroundStyle(.orange)
                    } else {
                        Text("Auto Service+ sends this reason when you trigger a request.")
                            .foregroundStyle(.secondary)
                    }
                    LabeledContent("Keyboard shortcut") {
                        Text(model.shortcut.label).monospaced()
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    }
                    HStack {
                        Button(model.recording ? "Cancel Recording" : "Record Shortcut…") { model.recordShortcut() }
                        Button("Restore Default") { model.restoreShortcut() }
                        Button("Test Shortcut") { model.testShortcut() }.disabled(model.recording)
                    }
                    if !model.shortcutStatus.isEmpty {
                        Text(model.shortcutStatus).foregroundStyle(.secondary)
                    }
                }
                Section("Startup and access") {
                    Toggle("Show in menu bar", isOn: $model.showMenu)
                    Toggle("Open at login", isOn: Binding(
                        get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                        set: { model.setLogin($0) }
                    ))
                    if model.loginStatus == .requiresApproval {
                        Text("Approve Auto Service+ in Login Items in System Settings.")
                            .foregroundStyle(.secondary)
                    }
                    if !model.loginError.isEmpty {
                        Text(model.loginError).foregroundStyle(.secondary)
                    }
                    LabeledContent("Accessibility") {
                        Label(model.accessibility ? "Enabled" : "Permission required",
                              systemImage: model.accessibility ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .foregroundStyle(model.accessibility ? Color.green : Color.orange)
                    }
                    if !model.accessibility {
                        Button("Open Accessibility Settings…") { model.openAccessibility() }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Quit Auto Service+") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(24)
        .frame(width: 520, height: 605, alignment: .topLeading)
    }
}
