import XCTest

#if os(iOS)
import UIKit

@MainActor
final class RightToLeftLocalizationTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testArabicNavigationAndStamps() {
        verifyNavigationAndStamps(
            language: "ar", locale: "ar_SA", newMosaic: "فسيفساء جديدة", firstLetter: "ا"
        )
    }

    func testHebrewNavigationAndStamps() {
        verifyNavigationAndStamps(
            language: "he", locale: "he_IL", newMosaic: "פסיפס חדש", firstLetter: "א"
        )
    }

    func testUrduNavigationAndStamps() {
        verifyNavigationAndStamps(
            language: "ur", locale: "ur_PK", newMosaic: "نیا موزیک", firstLetter: "ا"
        )
    }

    func testArabicCropUsesImageCoordinates() throws {
        let app = localizedApp(language: "ar", locale: "ar_SA", tab: "studio")
        let size = CGSize(width: 320, height: 240)
        let source = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.systemOrange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("glyphcanvas-rtl-crop.png")
        try XCTUnwrap(source.pngData()).write(to: url)
        app.launchArguments += ["-debugLoadImagePath", url.path, "-debugShowCrop", "YES"]
        app.launch()

        let cancel = element("crop.cancel", in: app)
        let reset = element("crop.reset", in: app)
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(cancel.frame.midX, reset.frame.midX)

        let topLeft = element("crop.handle.topLeft", in: app)
        let topRight = element("crop.handle.topRight", in: app)
        XCTAssertTrue(topLeft.exists)
        XCTAssertTrue(topRight.exists)
        XCTAssertLessThan(topLeft.frame.midX, topRight.frame.midX)
        capture("ar-crop")

        app.buttons["crop.createMosaic"].tap()
        let preview = element("studio.artworkPreview", in: app)
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        let zoom = element("canvas.zoom", in: app)
        XCTAssertGreaterThan(zoom.frame.midX, preview.frame.midX)
        capture("ar-studio")
    }

    private func verifyNavigationAndStamps(language: String, locale: String, newMosaic: String, firstLetter: String) {
        let app = localizedApp(language: language, locale: locale, tab: "gallery")
        app.launch()

        let newButton = app.buttons["gallery.newMosaic"]
        XCTAssertTrue(newButton.waitForExistence(timeout: 8))
        XCTAssertEqual(newButton.label, newMosaic)
        capture("\(language)-home")
        XCTAssertGreaterThan(newButton.frame.midX, app.frame.midX)

        app.terminate()
        let tabIndex = app.launchArguments.firstIndex(of: "-debugTab")!
        app.launchArguments[app.launchArguments.index(after: tabIndex)] = "settings"
        app.launch()

        let style = app.buttons["settings.section.encoding"]
        XCTAssertTrue(style.waitForExistence(timeout: 8))
        style.tap()
        let preview = element("settings.stampPreview", in: app)
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertTrue((preview.value as? String)?.hasPrefix(firstLetter) == true, "\(preview)")
        capture("\(language)-stamp-settings")
    }

    private func localizedApp(language: String, locale: String, tab: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-debugTab", tab,
            "-debugArtworkLibrary", UUID().uuidString
        ]
        return app
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
#endif
