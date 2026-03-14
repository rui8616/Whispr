import XCTest
@testable import Whispr

final class TextInjectorTests: XCTestCase {

    let injector = TextInjector()

    // MARK: - Basic Injection

    func testInjectEmptyStringNoOp() {
        // Should not crash or throw when injecting empty text
        injector.injectText("")
    }

    func testInjectNonEmptyString() {
        // Integration test: injects text at cursor position
        // This test verifies the method doesn't crash.
        // Actual text injection depends on system accessibility permissions
        // and a focused text field — best verified via manual testing.
        injector.injectText("测试文本")
    }

    func testInjectUnicodeText() {
        // Verify Unicode/CJK text doesn't crash the injector
        injector.injectText("中英混合 Hello World 你好世界")
    }

    func testInjectLongText() {
        // Verify long text (near AX limit ~2040 chars) doesn't crash
        let longText = String(repeating: "测试", count: 500) // 1000 chars
        injector.injectText(longText)
    }
}
