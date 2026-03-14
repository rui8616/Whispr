import Foundation
import Carbon.HIToolbox

struct ShortcutConfig {
    var carbonKeyCode: Int
    var carbonModifiers: Int

    // Default: Option + Space
    static let defaultKeyCode = Int(kVK_Space)
    static let defaultModifiers = optionKey

    private static let keyCodeKey = "shortcut_keyCode"
    private static let modifiersKey = "shortcut_modifiers"

    static func load() -> ShortcutConfig {
        let defaults = UserDefaults.standard
        let hasStored = defaults.object(forKey: keyCodeKey) != nil
        return ShortcutConfig(
            carbonKeyCode: hasStored ? defaults.integer(forKey: keyCodeKey) : defaultKeyCode,
            carbonModifiers: hasStored ? defaults.integer(forKey: modifiersKey) : defaultModifiers
        )
    }

    static func save(carbonKeyCode: Int, carbonModifiers: Int) {
        let defaults = UserDefaults.standard
        defaults.set(carbonKeyCode, forKey: keyCodeKey)
        defaults.set(carbonModifiers, forKey: modifiersKey)
    }
}
