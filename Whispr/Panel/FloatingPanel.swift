import AppKit
import SwiftUI
import ApplicationServices

/// Non-activating floating panel that displays near the cursor during recording.
/// Must use `.nonactivatingPanel` at init time — cannot be changed after.
final class FloatingPanel: NSPanel {

    init<Content: View>(contentView: Content) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 70),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .utilityWindow

        let hostingView = NSHostingView(rootView: contentView)
        self.contentView = hostingView
    }

    func show(near point: CGPoint) {
        // Position panel slightly below and to the right of the cursor
        let panelOrigin = NSPoint(
            x: point.x + 8,
            y: point.y - frame.height - 8
        )
        setFrameOrigin(panelOrigin)
        orderFrontRegardless()
    }

    func dismiss() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.orderOut(nil)
            self?.alphaValue = 1
        })
    }

    // MARK: - Cursor Position Detection (T016)

    /// Get the screen position of the text cursor using Accessibility API.
    /// Falls back to mouse location if AX fails.
    static func getCursorScreenPosition() -> CGPoint {
        let systemWide = AXUIElementCreateSystemWide()

        var focusedElement: AnyObject?
        let focusResult = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedElement
        )

        if focusResult == .success, let element = focusedElement {
            // CF bridging cast — guaranteed to succeed for AXUIElement
            let axElement = element as! AXUIElement

            // Get selected text range
            var selectedRange: AnyObject?
            let rangeResult = AXUIElementCopyAttributeValue(
                axElement,
                kAXSelectedTextRangeAttribute as CFString,
                &selectedRange
            )

            if rangeResult == .success, let range = selectedRange {
                // Get bounds for the text range
                var bounds: AnyObject?
                let boundsResult = AXUIElementCopyParameterizedAttributeValue(
                    axElement,
                    kAXBoundsForRangeParameterizedAttribute as CFString,
                    range,
                    &bounds
                )

                if boundsResult == .success, let boundsValue = bounds {
                    var rect = CGRect.zero
                    // CF bridging cast — guaranteed to succeed for AXValue
                    if AXValueGetValue(boundsValue as! AXValue, .cgRect, &rect) {
                        // Convert from AX coordinates (top-left origin)
                        // to AppKit coordinates (bottom-left origin)
                        if let screen = NSScreen.main {
                            let screenHeight = screen.frame.height
                            let appKitY = screenHeight - rect.origin.y - rect.height
                            return CGPoint(x: rect.origin.x, y: appKitY)
                        }
                        return CGPoint(x: rect.origin.x, y: rect.origin.y)
                    }
                }
            }
        }

        // Fallback: use mouse location
        return NSEvent.mouseLocation
    }
}
