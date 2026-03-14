import SwiftUI
import Carbon.HIToolbox

struct ShortcutRecorderView: View {
    let name: ShortcutName
    @State private var isRecording = false
    @State private var currentConfig: ShortcutConfig?
    @State private var eventMonitor: Any?
    var onShortcutChanged: ((Int, Int) -> Void)?

    var body: some View {
        Button {
            if isRecording {
                stopRecording()
            } else {
                startRecording()
            }
        } label: {
            Text(displayText)
                .font(.system(.body, design: .rounded))
                .frame(minWidth: 120)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .onAppear {
            currentConfig = ShortcutConfig.load()
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var displayText: String {
        if isRecording {
            return "请按下快捷键..."
        }
        if let config = currentConfig {
            return shortcutDescription(keyCode: config.carbonKeyCode, modifiers: config.carbonModifiers)
        }
        return "点击录制"
    }

    private func startRecording() {
        isRecording = true

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard !event.modifiers.isEmpty || event.specialKey != nil else {
                if event.keyCode == kVK_Escape {
                    stopRecording()
                    return nil
                }
                NSSound.beep()
                return nil
            }

            let modifiers = event.modifierFlags
                .intersection(.deviceIndependentFlagsMask)
                .subtracting([.capsLock, .numericPad])

            // Escape cancels recording
            if modifiers.isEmpty && event.keyCode == kVK_Escape {
                stopRecording()
                return nil
            }

            // Shift alone is not enough
            guard !modifiers.subtracting([.shift, .function]).isEmpty
                    || isSpecialFunctionKey(Int(event.keyCode)) else {
                NSSound.beep()
                return nil
            }

            let carbonMods = modifiers.carbonValue
            let keyCode = Int(event.keyCode)
            ShortcutConfig.save(carbonKeyCode: keyCode, carbonModifiers: carbonMods)
            currentConfig = ShortcutConfig(carbonKeyCode: keyCode, carbonModifiers: carbonMods)
            onShortcutChanged?(keyCode, carbonMods)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false

        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    // MARK: - Display helpers

    private func shortcutDescription(keyCode: Int, modifiers: Int) -> String {
        let mods = modifierSymbols(modifiers)
        let key = keyString(for: keyCode)
        return mods + key
    }

    private func modifierSymbols(_ carbonModifiers: Int) -> String {
        var result = ""
        if carbonModifiers & controlKey != 0 { result += "⌃" }
        if carbonModifiers & optionKey != 0 { result += "⌥" }
        if carbonModifiers & shiftKey != 0 { result += "⇧" }
        if carbonModifiers & cmdKey != 0 { result += "⌘" }
        return result
    }

    private func keyString(for keyCode: Int) -> String {
        switch keyCode {
        case Int(kVK_Space): return "Space"
        case Int(kVK_Return): return "↩"
        case Int(kVK_Delete): return "⌫"
        case Int(kVK_ForwardDelete): return "⌦"
        case Int(kVK_Escape): return "⎋"
        case Int(kVK_Tab): return "⇥"
        case Int(kVK_Home): return "↖"
        case Int(kVK_End): return "↘"
        case Int(kVK_PageUp): return "⇞"
        case Int(kVK_PageDown): return "⇟"
        case Int(kVK_UpArrow): return "↑"
        case Int(kVK_DownArrow): return "↓"
        case Int(kVK_LeftArrow): return "←"
        case Int(kVK_RightArrow): return "→"
        case Int(kVK_F1): return "F1"
        case Int(kVK_F2): return "F2"
        case Int(kVK_F3): return "F3"
        case Int(kVK_F4): return "F4"
        case Int(kVK_F5): return "F5"
        case Int(kVK_F6): return "F6"
        case Int(kVK_F7): return "F7"
        case Int(kVK_F8): return "F8"
        case Int(kVK_F9): return "F9"
        case Int(kVK_F10): return "F10"
        case Int(kVK_F11): return "F11"
        case Int(kVK_F12): return "F12"
        default: break
        }

        if let char = characterForKeyCode(keyCode) {
            return char.uppercased()
        }
        return "?"
    }

    private func characterForKeyCode(_ keyCode: Int) -> String? {
        var source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        var layoutDataPtr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        // Chinese IME etc. don't have layout data — fall back to ASCII keyboard
        if layoutDataPtr == nil {
            source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
            layoutDataPtr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        }
        guard let layoutDataPtr else {
            return nil
        }
        let layoutData = unsafeBitCast(layoutDataPtr, to: CFData.self)
        let layout = unsafeBitCast(CFDataGetBytePtr(layoutData), to: UnsafePointer<UCKeyboardLayout>.self)

        var deadKeyState: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length: Int = 0

        let status = UCKeyTranslate(
            layout,
            UInt16(keyCode),
            UInt16(kUCKeyActionDisplay),
            0,
            UInt32(LMGetKbdType()),
            UInt32(kUCKeyTranslateNoDeadKeysBit),
            &deadKeyState,
            chars.count,
            &length,
            &chars
        )

        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: length)
    }

    private func isSpecialFunctionKey(_ keyCode: Int) -> Bool {
        let functionKeys: [Int] = [
            Int(kVK_F1), Int(kVK_F2), Int(kVK_F3), Int(kVK_F4), Int(kVK_F5), Int(kVK_F6),
            Int(kVK_F7), Int(kVK_F8), Int(kVK_F9), Int(kVK_F10), Int(kVK_F11), Int(kVK_F12),
        ]
        return functionKeys.contains(keyCode)
    }
}

// MARK: - Shortcut name identifier

enum ShortcutName {
    case toggleRecording
}

// MARK: - Carbon modifier conversion

private extension NSEvent.ModifierFlags {
    var carbonValue: Int {
        var result = 0
        if contains(.control) { result |= controlKey }
        if contains(.option) { result |= optionKey }
        if contains(.shift) { result |= shiftKey }
        if contains(.command) { result |= cmdKey }
        return result
    }
}

private extension NSEvent {
    var modifiers: NSEvent.ModifierFlags {
        modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad])
    }
}
