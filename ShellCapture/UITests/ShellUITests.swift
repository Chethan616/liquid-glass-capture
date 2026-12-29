// Rotates the simulator with XCUIDevice (the reliable way) and screenshots.
// testOwnScenes: our capture app's scenes, portrait then landscape.
// testFiles / testPreview: Apple's Files and Preview opening our sample PDF;
// their screenshots go to APPLE_DIR, which only the private repo keeps.
// Settings come from TEST_RUNNER_* environment variables (xcodebuild passes them).
import XCTest

final class ShellUITests: XCTestCase {
    let env = ProcessInfo.processInfo.environment
    var tag: String { env["TAG"] ?? "device" }

    override func setUp() { continueAfterFailure = true }

    /// Writes the element tree (labels and frames) beside a screenshot, for measuring.
    func tree(_ app: XCUIApplication, _ name: String, _ dir: String?) {
        guard let dir, !dir.isEmpty else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent(name + ".txt")
        try? app.debugDescription.write(to: url, atomically: true, encoding: .utf8)
    }

    func save(_ name: String, _ dir: String?) {
        guard let dir, !dir.isEmpty else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent(name + ".png")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do { try XCUIScreen.main.screenshot().pngRepresentation.write(to: url); print("SHOT ok \(name)") }
        catch { print("SHOT fail \(name): \(error.localizedDescription)") }
    }

    func turn(_ o: UIDeviceOrientation) { XCUIDevice.shared.orientation = o; sleep(2) }

    /// Taps the first element whose label equals or contains `label`; logs the step.
    @discardableResult
    func tap(_ app: XCUIApplication, _ label: String, contains: Bool = false, wait: TimeInterval = 3) -> Bool {
        let pred = contains ? NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", label, label)
                            : NSPredicate(format: "label == %@", label)
        let el = app.descendants(matching: .any).matching(pred).firstMatch
        if el.waitForExistence(timeout: wait) && el.isHittable {
            el.tap(); print("STEP ok \(label)"); sleep(2); return true
        }
        print("STEP missing \(label)"); return false
    }

    func tapCentre(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).tap(); sleep(2)
    }

    func testOwnScenes() {
        guard let dir = env["SHOT_DIR"], let scenes = env["SCENES"] else { return }
        let app = XCUIApplication()
        for (name, o) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            turn(o)
            for s in scenes.split(separator: ",") {
                app.launchArguments = ["-scene", String(s)]
                app.launch()
                sleep(s == "quicklook" ? 9 : 4)
                save("\(tag)-\(name)-\(s)", dir)
            }
        }
        app.terminate()
        turn(.portrait)
    }

    /// Taps the first of `labels` found (exact first, then "contains").
    @discardableResult
    func tapAny(_ app: XCUIApplication, _ labels: [String], wait: TimeInterval = 2) -> Bool {
        for l in labels where tap(app, l, wait: wait) { return true }
        for l in labels where tap(app, l, contains: true, wait: 1) { return true }
        return false
    }

    /// One orientation's screens: rest, bars toggled, title menu, More, Markup, find, sidebar.
    func viewerSet(_ app: XCUIApplication, _ dir: String?, _ p: String) {
        save("\(p)-1-rest", dir); tree(app, "\(p)-1-rest", dir)
        tapCentre(app); save("\(p)-2-tap", dir); tapCentre(app)
        if tap(app, "Report-2026", contains: true, wait: 2) { save("\(p)-3-title-menu", dir); tapCentre(app) }
        if tapAny(app, ["More", "More Options"]) { save("\(p)-4-more", dir); tapCentre(app) }
        if tapAny(app, ["Markup", "Show Markup"]) {
            sleep(1); save("\(p)-5-markup", dir); tree(app, "\(p)-5-markup", dir)
            if tapAny(app, ["Add", "Add Annotation"]) { save("\(p)-5b-markup-add", dir); tapCentre(app) }
            _ = tapAny(app, ["Markup", "Done"])
        }
        if tapAny(app, ["Search", "Find"]) {
            sleep(1); app.typeText("budget"); sleep(2); save("\(p)-6-find", dir)
            _ = tapAny(app, ["Close", "Done", "Cancel"])
        }
        if tapAny(app, ["Sidebar", "Show Sidebar", "Thumbnails"]) {
            save("\(p)-7-sidebar", dir); _ = tapAny(app, ["Sidebar", "Hide Sidebar", "Thumbnails"])
        }
    }

    /// Opens the sample PDF from a document browser (Files or Preview) and shoots the viewer.
    func openSample(_ app: XCUIApplication, _ dir: String?, _ prefix: String) {
        turn(.portrait)
        app.launch(); sleep(5)
        save("\(prefix)-0-launch", dir)
        tap(app, "Browse")
        let local = tag.contains("ipad") ? "On My iPad" : "On My iPhone"
        if !tap(app, local) { tap(app, "Back"); tap(app, local) }
        save("\(prefix)-0-folder", dir)
        guard tap(app, "Report-2026", contains: true, wait: 8) else { save("\(prefix)-x-nofile", dir); return }
        sleep(4)
        viewerSet(app, dir, "\(prefix)-portrait")
        turn(.landscapeLeft); sleep(2)
        viewerSet(app, dir, "\(prefix)-landscape")
        turn(.portrait)
        app.terminate()
    }

    /// Files opening the sample: the viewer at rest, portrait and landscape, with its element tree.
    func testFiles() {
        guard let dir = env["APPLE_DIR"] else { return }
        let app = XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp")
        let p = "\(tag)-files"
        turn(.portrait); app.launch(); sleep(4)
        tap(app, "Browse", wait: 3)
        let local = tag.contains("ipad") ? "On My iPad" : "On My iPhone"
        if !tap(app, local, wait: 3) { tap(app, "Back", wait: 2); tap(app, local, wait: 3) }
        guard tap(app, "Report-2026", contains: true, wait: 6) else { save("\(p)-x-nofile", dir); return }
        sleep(4); save("\(p)-portrait", dir); tree(app, "\(p)-portrait", dir)
        turn(.landscapeLeft); sleep(2); save("\(p)-landscape", dir); tree(app, "\(p)-landscape", dir)
        turn(.portrait); app.terminate()
    }

    func testPreview() {
        guard let dir = env["APPLE_DIR"], let id = env["PREVIEW_ID"], !id.isEmpty else { return }
        openSample(XCUIApplication(bundleIdentifier: id), dir, "\(tag)-preview")
    }
}
