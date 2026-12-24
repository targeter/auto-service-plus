import AppKit
import Carbon

struct Shortcut: Codable, Equatable {
    let key: UInt32
    let modifiers: UInt32
    let label: String

    static let standard = Shortcut(key: UInt32(kVK_ANSI_Y),
                                   modifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey),
                                   label: "⌃⌥⇧⌘Y")

    init(key: UInt32, modifiers: UInt32, label: String) {
        self.key = key
        self.modifiers = modifiers
        self.label = label
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags
        guard flags.contains(.control) || flags.contains(.option) || flags.contains(.command) else { return nil }
        guard let characters = event.characters(byApplyingModifiers: []),
              let character = characters.first, character.isLetter || character.isNumber else { return nil }
        var flagsValue: UInt32 = 0
        var name = ""
        for (flag, carbon, symbol) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"),
                                       (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"),
                                       (.command, cmdKey, "⌘")] where flags.contains(flag) {
            flagsValue |= UInt32(carbon)
            name += symbol
        }
        self.init(key: UInt32(event.keyCode), modifiers: flagsValue, label: name + character.uppercased())
    }
}

final class GlobalShortcut {
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var generation: UInt32 = 0
    private var held = false
    var onPress: (() -> Void)?

    init() {
        var events = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
            var id = EventHotKeyID()
            let status = GetEventParameter(event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == 0x41555350, id.id == owner.generation else {
                return OSStatus(eventNotHandledErr)
            }
            if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
                owner.held = false
            } else if !owner.held {
                owner.held = true
                owner.onPress?()
            }
            return noErr
        }, events.count, &events, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func register(_ shortcut: Shortcut) -> Bool {
        guard handler != nil else { return false }
        let next = generation &+ 1
        var newReference: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.key, shortcut.modifiers,
                                         EventHotKeyID(signature: 0x41555350, id: next),
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &newReference)
        guard status == noErr, let newReference else { return false }
        if let reference { UnregisterEventHotKey(reference) }
        reference = newReference
        generation = next
        held = false
        return true
    }

    deinit {
        if let reference { UnregisterEventHotKey(reference) }
        if let handler { RemoveEventHandler(handler) }
    }
}
