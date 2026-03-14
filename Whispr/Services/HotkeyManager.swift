import AppKit
import HotKey
import Carbon.HIToolbox

final class HotkeyManager {
    var onToggle: (() -> Void)?

    private var hotKey: HotKey?

    func register() {
        let config = ShortcutConfig.load()
        applyHotKey(keyCode: config.carbonKeyCode, modifiers: config.carbonModifiers)
    }

    func updateShortcut(carbonKeyCode: Int, carbonModifiers: Int) {
        ShortcutConfig.save(carbonKeyCode: carbonKeyCode, carbonModifiers: carbonModifiers)
        applyHotKey(keyCode: carbonKeyCode, modifiers: carbonModifiers)
    }

    private func applyHotKey(keyCode: Int, modifiers: Int) {
        // Convert Carbon key code to HotKey's Key enum
        guard let key = Key(carbonKeyCode: UInt32(keyCode)) else { return }
        let nsModifiers = carbonToNSModifiers(modifiers)

        hotKey = HotKey(key: key, modifiers: nsModifiers)
        hotKey?.keyDownHandler = { [weak self] in
            self?.onToggle?()
        }
    }

    private func carbonToNSModifiers(_ carbon: Int) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbon & cmdKey != 0 { flags.insert(.command) }
        if carbon & optionKey != 0 { flags.insert(.option) }
        if carbon & controlKey != 0 { flags.insert(.control) }
        if carbon & shiftKey != 0 { flags.insert(.shift) }
        return flags
    }
}
