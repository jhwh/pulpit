import XCTest
import UIKit
import RoyalVNCKit
@testable import TailRemote

final class PadInputTests: XCTestCase {
    let desktop = CGSize(width: 5120, height: 2880)

    func testDirectTouchInPortraitAndLandscape() throws {
        for size in [CGSize(width: 834, height: 1194), CGSize(width: 1194, height: 834), CGSize(width: 356, height: 500)] {
            let frame = RemoteGeometry.aspectFitRect(imageSize: desktop, in: CGRect(origin: .zero, size: size))
            let midpoint = try XCTUnwrap(RemoteGeometry.desktopPoint(CGPoint(x: size.width / 2, y: size.height / 2),
                                                                    imageRect: frame, framebuffer: desktop))
            XCTAssertEqual(midpoint.x, 2560, accuracy: 0.001)
            XCTAssertEqual(midpoint.y, 1440, accuracy: 0.001)
            XCTAssertNil(RemoteGeometry.desktopPoint(.zero, imageRect: frame, framebuffer: desktop))
        }
    }

    func testZoomedTouchAndClampedDrag() {
        let rect = CGRect(x: -100, y: -300, width: 2048, height: 1152)
        XCTAssertEqual(RemoteGeometry.desktopPoint(CGPoint(x: 412, y: 276), imageRect: rect, framebuffer: desktop),
                       CGPoint(x: 1280, y: 1440))
        XCTAssertEqual(RemoteGeometry.desktopPoint(CGPoint(x: 3000, y: -505), imageRect: rect, framebuffer: desktop,
                                                   clampEdges: true), CGPoint(x: 5119, y: 0))
        XCTAssertNil(RemoteGeometry.desktopPoint(.zero, imageRect: .zero, framebuffer: desktop))
        XCTAssertNil(RemoteGeometry.desktopPoint(CGPoint(x: CGFloat.nan, y: 1), imageRect: rect, framebuffer: desktop))
    }

    func testMiniPortraitTrackpadNeverShrinksFittedDesktop() {
        for size in [CGSize(width: 756, height: 1158), CGSize(width: 744, height: 1133)] {
            let view = CGSize(width: size.width, height: size.height - 44)
            for image in [desktop, CGSize(width: 3024, height: 1964)] {
                let height = RemoteGeometry.trackpadHeight(view: view, framebuffer: image)
                XCTAssertGreaterThan(height, 260)
                let rect = CGRect(x: 0, y: 0, width: view.width, height: view.height - height - 60)
                XCTAssertEqual(RemoteGeometry.aspectFitRect(imageSize: image, in: rect).width,
                               size.width, accuracy: 0.01)
            }
        }
        XCTAssertEqual(RemoteGeometry.trackpadHeight(view: CGSize(width: 1158, height: 756),
                                                     framebuffer: desktop), 0)
    }

    func testTypingFillsMiniWidthAndKeepsCursorVisible() {
        for size in [CGSize(width: 1158, height: 310), CGSize(width: 1133, height: 290)] {
            let bounds = CGRect(origin: .zero, size: size)
            let base = RemoteGeometry.aspectFitRect(imageSize: desktop, in: bounds)
            let scale = RemoteGeometry.typingZoom(base: base, bounds: bounds)
            XCTAssertGreaterThan(scale, 1)
            for point in [CGPoint.zero, CGPoint(x: 2560, y: 1440), CGPoint(x: 5119, y: 2879)] {
                let offset = RemoteGeometry.offsetCentering(point, framebuffer: desktop, base: base,
                                                             scale: scale, bounds: bounds)
                let zoomed = RemoteGeometry.zoomedRect(baseRect: base, zoomScale: scale, panOffset: offset)
                XCTAssertEqual(zoomed.width, size.width, accuracy: 0.01)
                let cursorY = zoomed.minY + point.y * zoomed.height / desktop.height
                XCTAssertGreaterThanOrEqual(cursorY, -0.01)
                XCTAssertLessThanOrEqual(cursorY, size.height + 0.01)
            }
        }
    }

    func testPolishTextAndLineEndings() {
        XCTAssertEqual(RemoteKeys.text("aąłŹ\t\r\nó\u{0}").map(\.rawValue),
                       [97, 0x01000105, 0x01000142, 0x01000179, 0xff09, 0xff0d, 0xf3])
        XCTAssertEqual(RemoteKeys.text("z\u{307}"), RemoteKeys.text("ż"))
    }

    @MainActor
    func testNewCanvasDoesNotReplayZoomFromBeforeResize() async {
        let old = RemoteCanvasUIView()
        old.update(image: nil, framebufferSize: desktop, cursorPoint: .zero)
        old.zoomID = 1
        XCTAssertEqual(old.zoomScale, 2)
        old.fitID = 1
        let fresh = RemoteCanvasUIView(fitID: old.fitID, zoomID: old.zoomID)
        fresh.fitID = old.fitID
        fresh.zoomID = old.zoomID
        fresh.update(image: nil, framebufferSize: CGSize(width: 1280, height: 800), cursorPoint: .zero)
        XCTAssertEqual(fresh.zoomScale, 1)
        fresh.zoomID += 1
        XCTAssertEqual(fresh.zoomScale, 2)
        fresh.update(image: nil, framebufferSize: desktop, cursorPoint: .zero)
        XCTAssertEqual(fresh.zoomScale, 1)
    }

    @MainActor
    func testHeldKeyRepeatsUntilKeyUpOrFocusLoss() async throws {
        let keys = RemoteHardwareKeys(delay: .milliseconds(10))
        for cancel in [false, true] {
            let repeated = expectation(description: "Initial stroke and first repeat")
            var strokes = 0
            keys.begin(.keyboardDeleteOrBackspace, repeatable: true) {
                strokes += 1
                if strokes == 2 { repeated.fulfill() }
            }
            XCTAssertEqual(strokes, 1)
            await fulfillment(of: [repeated], timeout: 2)
            if cancel {
                keys.cancel()
                XCTAssertFalse(keys.end(.keyboardDeleteOrBackspace))
            } else {
                XCTAssertTrue(keys.end(.keyboardDeleteOrBackspace))
            }
            let atRelease = strokes
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(strokes, atRelease)
        }
    }

    @MainActor
    func testShortcutDoesNotRepeatOrReadLocalPasteboard() async throws {
        let field = RemoteKeyboardTextField()
        var strokes: [RemoteKeys] = []
        field.onStroke = { strokes.append($0) }
        field.onText = { _ in XCTFail("Local pasteboard text must not be forwarded") }
        XCTAssertFalse(field.canPerformAction(#selector(UIResponderStandardEditActions.paste(_:)), withSender: nil))
        let keys = RemoteHardwareKeys(delay: .milliseconds(10))
        keys.begin(.keyboardV, repeatable: false) { field.paste(nil) }
        try await Task.sleep(for: .milliseconds(90))
        XCTAssertTrue(keys.end(.keyboardV))
        XCTAssertEqual(strokes, [.command("v")])
    }

    func testPhysicalKeyboard() {
        XCTAssertEqual(RemoteKeys.hardware(.keyboardC, flags: [.command], unmodified: "c"), .command("c"))
        XCTAssertEqual(RemoteKeys.hardware(.keyboardRightArrow, flags: [.shift, .alternate], unmodified: ""),
                       RemoteKeys(.rightArrow, modifiers: [.option, .shift]))
        XCTAssertEqual(RemoteKeys.hardware(.keyboardEscape, flags: [], unmodified: ""), RemoteKeys(.escape))
        XCTAssertEqual(RemoteKeys.hardware(.keyboardF12, flags: [], unmodified: ""), RemoteKeys(.f12))
        XCTAssertNil(RemoteKeys.hardware(.keyboardA, flags: [.alternate], unmodified: "a"))
        XCTAssertNil(RemoteKeys.hardware(.keyboardZ, flags: [.shift], unmodified: "z"))
    }

    @MainActor
    func testSoftwareKeyboardCommitsTextOnlyOnceAndHandlesBackspace() async {
        let field = RemoteKeyboardTextField()
        var text: [String] = []
        var strokes: [RemoteKeys] = []
        field.onText = { text.append($0) }
        field.onStroke = { strokes.append($0) }
        field.insertText("Późną jesienią")
        field.deleteBackward()
        field.insertText("\n")
        XCTAssertEqual(text.joined(), "Późną jesienią")
        XCTAssertEqual(strokes, [RemoteKeys(.delete), RemoteKeys(.return)])
        XCTAssertTrue(field.text?.isEmpty == true)
    }
}
