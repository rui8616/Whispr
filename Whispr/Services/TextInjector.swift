import AppKit
import ApplicationServices
import Carbon

final class TextInjector {

    /// Inject text at the current cursor position.
    /// Uses clipboard + Cmd+V as primary method (works with Chrome, Warp, Electron apps, etc.)
    /// Falls back to Accessibility API for apps that support it.
    func injectText(_ text: String) async {
        guard !text.isEmpty else { return }

        // Check for Secure Input (password fields) — skip injection
        if IsSecureEventInputEnabled() {
            return
        }

        // Try Accessibility API first (instant, no clipboard disruption)
        if injectViaAccessibility(text) {
            return
        }

        // Fallback: clipboard + simulated Cmd+V (works with most apps)
        await injectViaClipboard(text)
    }

    // MARK: - Accessibility API Path

    private func injectViaAccessibility(_ text: String) -> Bool {
        let systemWide = AXUIElementCreateSystemWide()

        var focusedElement: AnyObject?
        let focusResult = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedElement
        )
        guard focusResult == .success, let element = focusedElement else {
            return false
        }

        // CF bridging cast — guaranteed to succeed for AXUIElement
        let axElement = element as! AXUIElement

        // Try inserting at selected text range (replaces selection or inserts at cursor)
        var selectedRange: AnyObject?
        let rangeResult = AXUIElementCopyAttributeValue(
            axElement,
            kAXSelectedTextRangeAttribute as CFString,
            &selectedRange
        )

        if rangeResult == .success {
            let setResult = AXUIElementSetAttributeValue(
                axElement,
                kAXSelectedTextAttribute as CFString,
                text as CFTypeRef
            )
            if setResult == .success {
                return true
            }
        }

        return false
    }

    // MARK: - Clipboard + Paste Path

    private func injectViaClipboard(_ text: String) async {
        let pasteboard = NSPasteboard.general

        // Save original clipboard content
        let originalChangeCount = pasteboard.changeCount
        let originalItems = saveClipboard(pasteboard)

        // Write text to clipboard
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // Mark as transient so clipboard managers ignore it
        pasteboard.setData(
            Data(),
            forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
        )

        // Wait for clipboard to propagate to other processes
        try? await Task.sleep(for: .milliseconds(50))

        // Simulate Cmd+V with a private event source (no inherited modifier state)
        simulatePaste()

        // Wait for target app to process the paste
        try? await Task.sleep(for: .milliseconds(200))

        // Restore original clipboard if it hasn't been changed by something else
        if pasteboard.changeCount == originalChangeCount + 1 {
            restoreClipboard(pasteboard, items: originalItems)
        }
    }

    private func simulatePaste() {
        // Use .privateState to create events independent of current keyboard state.
        // This avoids inheriting held modifier keys (e.g. Option from the hotkey).
        let source = CGEventSource(stateID: .privateState)
        source?.localEventsSuppressionInterval = 0.0

        // V key = keycode 0x09
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)

        // Set ONLY Command flag — no other modifiers
        keyDown?.flags = .maskCommand
        keyUp?.flags = .maskCommand

        keyDown?.post(tap: .cgAnnotatedSessionEventTap)
        keyUp?.post(tap: .cgAnnotatedSessionEventTap)
    }

    // MARK: - Clipboard Save/Restore

    private func saveClipboard(_ pasteboard: NSPasteboard) -> [[String: Data]] {
        pasteboard.pasteboardItems?.map { item in
            var dict: [String: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type.rawValue] = data
                }
            }
            return dict
        } ?? []
    }

    private func restoreClipboard(_ pasteboard: NSPasteboard, items: [[String: Data]]) {
        guard !items.isEmpty else { return }
        pasteboard.clearContents()
        for itemDict in items {
            let item = NSPasteboardItem()
            for (typeString, data) in itemDict {
                item.setData(data, forType: NSPasteboard.PasteboardType(typeString))
            }
            pasteboard.writeObjects([item])
        }
    }
}
