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
    func tap(_ app: XCUIApplication, _ label: String, contains: Bool = false, wait: TimeInterval = 5) -> Bool {
        let pred = contains ? NSPredicate(format: "label CONTAINS[c] %@", label) : NSPredicate(format: "label == %@", label)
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

    /// Opens the sample PDF from a document browser (Files or Preview) and shoots the viewer.
    func openSample(_ app: XCUIApplication, _ dir: String?, _ prefix: String) {
        turn(.portrait)
        app.launch(); sleep(5)
        save("\(prefix)-0-launch", dir)
        tap(app, "Browse")
        let local = tag.contains("ipad") ? "On My iPad" : "On My iPhone"
        if !tap(app, local) { tap(app, "Back"); tap(app, local) }
        save("\(prefix)-1-folder", dir)
        guard tap(app, "Report-2026", contains: true, wait: 8) else { save("\(prefix)-x-nofile", dir); return }
        sleep(4)
        save("\(prefix)-2-portrait", dir)
        tapCentre(app); save("\(prefix)-3-portrait-tap", dir); tapCentre(app)
        turn(.landscapeLeft); sleep(2)
        save("\(prefix)-4-landscape", dir)
        tapCentre(app); save("\(prefix)-5-landscape-tap", dir); tapCentre(app)
        if tap(app, "Markup") { save("\(prefix)-6-landscape-markup", dir); tap(app, "Markup") || tap(app, "Done") }
        if tap(app, "Search") || tap(app, "Find") { save("\(prefix)-7-landscape-find", dir); tap(app, "Close") || tap(app, "Done") }
        if tap(app, "More") { save("\(prefix)-8-landscape-more", dir); tapCentre(app) }
        if tap(app, "Sidebar") || tap(app, "Show Sidebar") { save("\(prefix)-9-landscape-sidebar", dir) }
        turn(.portrait); sleep(1)
        save("\(prefix)-10-portrait-after", dir)
        app.terminate()
    }

    func testFiles() {
        guard let dir = env["APPLE_DIR"] else { return }
        openSample(XCUIApplication(bundleIdentifier: "com.apple.DocumentsApp"), dir, "\(tag)-files")
    }

    func testPreview() {
        guard let dir = env["APPLE_DIR"], let id = env["PREVIEW_ID"], !id.isEmpty else { return }
        openSample(XCUIApplication(bundleIdentifier: id), dir, "\(tag)-preview")
    }
}
