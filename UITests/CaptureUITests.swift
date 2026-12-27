import XCTest

/// Each test drives one interaction while the CI script records the simulator
/// screen with `xcrun simctl io booted recordVideo`. MARK lines (epoch seconds)
/// are printed so the video can be aligned with the actions.
final class CaptureUITests: XCTestCase {
    var bg: String { ProcessInfo.processInfo.environment["CAPTURE_BG"] ?? "gradient" }

    override func setUp() {
        continueAfterFailure = true
    }

    func mark(_ s: String) {
        print(String(format: "MARK %.3f %@", Date().timeIntervalSince1970, s))
    }

    func launch(_ scene: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-scene", scene]
        app.launch()
        mark("launched \(scene)")
        sleep(2)
        return app
    }

    func point(_ app: XCUIApplication, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    func testPress() {
        let app = launch("press:\(bg)")
        let cx = app.frame.width / 2
        let targets: [(String, CGFloat)] = [("pressCircle", 200), ("pressCapsule", 360), ("pressClearCircle", 500), ("pressButton", 640), ("pressProminent", 730)]
        for (name, y) in targets {
            let p = point(app, cx, y)
            mark("hold-begin \(name)")
            p.press(forDuration: 1.5)
            mark("hold-end \(name)")
            sleep(2)
            mark("tap \(name)")
            p.tap()
            sleep(2)
        }
        // drag while pressed on the big circle: glass follows / stretches?
        mark("drag-begin pressCircle")
        point(app, cx, 200).press(forDuration: 0.5, thenDragTo: point(app, cx + 120, 260), withVelocity: XCUIGestureVelocity(150), thenHoldForDuration: 0.8)
        mark("drag-end pressCircle")
        sleep(2)
    }

    func testSegment() {
        let app = launch("controls:\(bg)")
        let seg = app.segmentedControls["segments"].exists ? app.segmentedControls["segments"] : app.segmentedControls.firstMatch
        XCTAssertTrue(seg.waitForExistence(timeout: 5))
        let f = seg.frame
        let y = f.midY
        let x0 = f.minX + f.width / 6, x2 = f.maxX - f.width / 6
        mark("seg-tap Two")
        point(app, f.midX, y).tap()
        sleep(2)
        mark("seg-drag One->Three")
        point(app, f.midX, y).press(forDuration: 0.3, thenDragTo: point(app, x2, y), withVelocity: XCUIGestureVelocity(200), thenHoldForDuration: 0.6)
        mark("seg-drag-end")
        sleep(2)
        mark("seg-drag Three->One slow")
        point(app, x2, y).press(forDuration: 0.3, thenDragTo: point(app, x0, y), withVelocity: XCUIGestureVelocity(80), thenHoldForDuration: 0.6)
        mark("seg-drag-end")
        sleep(2)
        mark("seg-hold One")
        point(app, x0, y).press(forDuration: 1.5)
        mark("seg-hold-end")
        sleep(2)
    }

    func testSlider() {
        let app = launch("controls:\(bg)")
        let s = app.sliders.firstMatch
        XCTAssertTrue(s.waitForExistence(timeout: 5))
        let f = s.frame
        let y = f.midY
        let knobX = f.minX + 0.3 * f.width
        mark("slider-hold")
        point(app, knobX, y).press(forDuration: 1.5)
        mark("slider-hold-end")
        sleep(2)
        mark("slider-drag right")
        point(app, knobX, y).press(forDuration: 0.4, thenDragTo: point(app, f.maxX - 20, y), withVelocity: XCUIGestureVelocity(150), thenHoldForDuration: 1.0)
        mark("slider-drag-end")
        sleep(2)
        mark("slider-drag left fast")
        point(app, f.maxX - 20, y).press(forDuration: 0.2, thenDragTo: point(app, f.minX + 20, y), withVelocity: XCUIGestureVelocity(600), thenHoldForDuration: 0.5)
        mark("slider-drag-end")
        sleep(2)
    }

    func testToggle() {
        let app = launch("controls:\(bg)")
        let t = app.switches["toggle1"].exists ? app.switches["toggle1"] : app.switches.firstMatch
        XCTAssertTrue(t.waitForExistence(timeout: 5))
        let sw = t.switches.firstMatch.exists ? t.switches.firstMatch : t
        let f = sw.frame
        let p = point(app, f.maxX - 26, f.midY)
        mark("toggle-tap on")
        p.tap()
        sleep(2)
        mark("toggle-tap off")
        p.tap()
        sleep(2)
        mark("toggle-hold")
        p.press(forDuration: 1.5)
        mark("toggle-hold-end")
        sleep(2)
    }

    func testMenu() {
        let app = launch("controls:\(bg)")
        let m = app.buttons["menu"].exists ? app.buttons["menu"] : app.buttons["Menu"]
        XCTAssertTrue(m.waitForExistence(timeout: 5))
        mark("menu-open")
        m.tap()
        sleep(3)
        mark("menu-close (tap outside)")
        point(app, 30, 60).tap()
        sleep(3)
        mark("menu-open-2")
        m.tap()
        sleep(2)
        mark("menu-select First")
        let first = app.buttons["First"]
        if first.exists { first.tap() } else { point(app, 30, 60).tap() }
        sleep(3)
    }

    func testToolbarMenu() {
        let app = launch("toolbar:\(bg)")
        mark("toolbar-idle")
        sleep(1)
        let more = app.buttons["More"].exists ? app.buttons["More"] : app.navigationBars.buttons.element(boundBy: max(0, app.navigationBars.buttons.count - 1))
        mark("toolbar-menu-open")
        more.tap()
        sleep(3)
        mark("toolbar-menu-close")
        point(app, app.frame.width / 2, app.frame.height / 2).tap()
        sleep(3)
    }

    func testMerge() {
        _ = launch("merge:\(bg)")
        mark("merge-start (app animates every 2s)")
        sleep(17)
        mark("merge-end")
    }
}
