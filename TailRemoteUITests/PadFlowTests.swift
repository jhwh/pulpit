import XCTest

final class PadFlowTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["--test-credentials", "--reset-credential-test"]
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testLandscapeSessionControlsAndBackground() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Requires the portrait iPad trackpad")
        // Avoid racing a SpringBoard rotation with process replacement on iPadOS 26.
        app.launch()
        let password = app.secureTextFields["remote-password"]
        XCTAssertTrue(password.waitForExistence(timeout: 6))
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForLayout(landscape: true)
        XCTAssertTrue(password.isHittable)
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        capture("SignIn")
        password.tap()
        password.typeText("synthetic-login\n")
        let keyboard = app.buttons["remote-keyboard"]
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["disconnect"].isHittable)
        capture("Desktop")
        app.buttons["touch-mode"].tap()
        XCTAssertTrue(app.buttons["touch-mode"].label.contains("Trackpad"))
        app.buttons["shortcuts"].tap()
        let spotlight = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Spotlight'")).firstMatch
        XCTAssertTrue(spotlight.waitForExistence(timeout: 3))
        capture("Shortcuts")
        spotlight.tap()
        app.buttons["tools"].tap()
        let hide = app.buttons["Hide Toolbar"]
        XCTAssertTrue(hide.waitForExistence(timeout: 3))
        XCTAssertTrue(hide.isHittable)
        capture("Options")
        hide.tap()
        let show = app.buttons["show-tools"]
        XCTAssertTrue(show.waitForExistence(timeout: 3))
        show.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        keyboard.tap()
        if app.keyboards.firstMatch.waitForExistence(timeout: 3) {
            capture("Keyboard")
            XCTAssertLessThanOrEqual(keyboard.frame.maxY, app.keyboards.firstMatch.frame.minY + 1)
            app.buttons["shortcuts"].tap()
            XCTAssertTrue(spotlight.waitForExistence(timeout: 3))
            XCTAssertTrue(spotlight.isHittable)
            capture("ShortcutsWithKeyboard")
            spotlight.tap()
            XCTAssertTrue(app.keyboards.firstMatch.exists)
        }
        keyboard.tap()
        XCUIDevice.shared.orientation = .portrait
        waitForLayout(landscape: false)
        XCTAssertTrue(app.buttons["disconnect"].waitForExistence(timeout: 3))
        let pad = app.otherElements["portrait-trackpad"]
        XCTAssertTrue(pad.waitForExistence(timeout: 3))
        capture("PortraitTrackpad")
        pad.swipeRight()
        app.buttons["pad-left"].tap()
        app.buttons["pad-right"].tap()
        app.buttons["zoom"].tap()
        app.buttons["fit"].tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(password.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["disconnect"].exists)
        XCTAssertFalse(app.buttons["connect-to-mac"].isEnabled)
    }

    func testPhoneTrackpadAndKeyboardAfterRotation() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "Requires the compact iPhone layout")
        app.launch()
        let password = app.secureTextFields["remote-password"]
        XCTAssertTrue(password.waitForExistence(timeout: 6))
        password.tap()
        password.typeText("synthetic-login\n")
        let mode = app.buttons["touch-mode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 6))
        XCTAssertEqual(mode.label, "Trackpad")
        let keyboard = app.buttons["remote-keyboard"]
        keyboard.tap()
        XCTAssertTrue(app.buttons["disconnect"].isHittable)
        keyboard.tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForLayout(landscape: true)
        XCTAssertTrue(app.buttons["disconnect"].isHittable)
        app.buttons["disconnect"].tap()
        XCTAssertTrue(password.waitForExistence(timeout: 6))
    }

    func testFirstLaunchAddsPersistsAndRemovesMac() {
        app.launchArguments.append("--empty-macs")
        app.launch()
        let addMac = app.buttons["add-mac"]
        XCTAssertTrue(addMac.waitForExistence(timeout: 6))
        let help = app.staticTexts["setup-instructions"]
        XCTAssertTrue(help.label.contains("whoami"))
        XCTAssertTrue(help.label.hasSuffix("to find your username."))
        XCTAssertLessThan(help.frame.maxY, addMac.frame.minY)
        XCTAssertTrue(app.buttons["import-macs"].isHittable)
        capture("Setup")
        addMac.tap()
        let save = app.buttons["save-mac"]
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        XCTAssertFalse(save.isEnabled)
        for (id, value) in [("mac-name", "Test Mac"), ("mac-address", "100.77.0.11"), ("mac-user", "tester")] {
            let field = app.textFields[id]
            field.tap()
            field.typeText(value)
        }
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let user = app.textFields["remote-username"]
        XCTAssertTrue(user.waitForExistence(timeout: 4))
        XCTAssertEqual(user.value as? String, "tester")
        XCTAssertFalse(app.buttons["connect-to-mac"].isEnabled)
        app.terminate()
        app.launchArguments = ["--test-credentials"]
        app.launch()
        let picker = app.buttons["mac-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 6))
        XCTAssertEqual(user.value as? String, "tester")
        XCTAssertTrue(app.staticTexts["100.77.0.11"].exists)
        picker.tap()
        app.buttons.matching(NSPredicate(format: "label == %@", "Remove Mac")).firstMatch.tap()
        let remove = app.buttons["Remove from Device"]
        XCTAssertTrue(remove.waitForExistence(timeout: 3))
        remove.tap()
        XCTAssertTrue(addMac.waitForExistence(timeout: 4))
        XCTAssertFalse(user.exists)
    }

    func testHelpAndAddressValidation() {
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let help = app.buttons["help"]
        XCTAssertTrue(help.waitForExistence(timeout: 6))
        capture("PortraitSignIn")
        help.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        capture("Help")
        done.tap()
        app.buttons["mac-picker"].tap()
        app.buttons["add-mac"].tap()
        let ip = app.textFields["mac-address"]
        XCTAssertTrue(ip.waitForExistence(timeout: 3))
        ip.tap()
        ip.typeText("192.168.10.1")
        XCTAssertFalse(app.buttons["save-mac"].isEnabled)
        ip.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "192.168.10.1".count))
        ip.typeText("100.77.0.11")
        XCTAssertTrue(app.buttons["save-mac"].isEnabled)
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["connect-to-mac"].isEnabled)
    }

    func testDirectTouchPositionsCursorAndIgnoresMargins() {
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["--test-remote-gestures", "--direct-touch"]
        app.launch()
        let canvas = app.otherElements["remote-gesture-canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 6))
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        let predicate = NSPredicate(format: "value CONTAINS 'clicks=1,'")
        let clicked = XCTNSPredicateExpectation(predicate: predicate, object: canvas)
        XCTAssertEqual(XCTWaiter.wait(for: [clicked], timeout: 3), .completed)
        let values = (canvas.value as? String ?? "").split(separator: ",")
        let x = values.first { $0.hasPrefix("x=") }.flatMap { Double($0.dropFirst(2)) } ?? -1
        XCTAssertEqual(x, 480, accuracy: 3)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        let extra = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS 'clicks=2,'"), object: canvas)
        extra.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [extra], timeout: 1), .completed)
    }

    private func waitForLayout(landscape: Bool) {
        let layout = NSPredicate { object, _ in
            guard let frame = (object as? XCUIApplication)?.frame, !frame.isEmpty else { return false }
            return landscape ? frame.width > frame.height : frame.height > frame.width
        }
        let ready = XCTNSPredicateExpectation(predicate: layout, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 6), .completed)
    }

    private func capture(_ name: String) {
        // Preserve the actual screen orientation even in PNG viewers that
        // ignore the orientation metadata on XCUIScreen screenshots.
        let screen = XCUIScreen.main.screenshot().image
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: screen.size, format: format)
        let png = renderer.pngData { _ in screen.draw(at: .zero) }
        let attachment = XCTAttachment(uniformTypeIdentifier: "public.png", name: name,
                                       payload: png, userInfo: nil)
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
