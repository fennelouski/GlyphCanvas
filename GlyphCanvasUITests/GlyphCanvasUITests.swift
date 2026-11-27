//
//  GlyphCanvasUITests.swift
//  GlyphCanvasUITests
//
//  Created by Nathan Fennel on 4/16/26.
//

import XCTest
#if os(iOS)
import UIKit
#endif

final class GlyphCanvasUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // XCUIAutomation Documentation
        // https://developer.apple.com/documentation/xcuiautomation
    }

    #if os(iOS)
    @MainActor
    func testNewMosaicOpensImageSources() {
        let app = XCUIApplication()
        app.launchArguments += ["-debugTab", "gallery"]
        app.launch()
        let newMosaic = app.buttons["gallery.newMosaic"]
        XCTAssertTrue(newMosaic.waitForExistence(timeout: 5))
        newMosaic.tap()

        XCTAssertTrue(app.buttons["Photos"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Files"].exists)
        XCTAssertTrue(app.buttons["Import from URL"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Choose image"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testStudioTuneAndSave() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-debugTab", "studio", "-debugLoadImagePath", try Self.writeSampleImage()]
        app.launch()

        let preview = app.descendants(matching: .any)["studio.artworkPreview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 15))

        let detail = app.sliders["Region size"]
        for _ in 0..<4 where !detail.isHittable { app.swipeUp() }
        XCTAssertTrue(detail.isHittable)
        detail.adjust(toNormalizedSliderPosition: 0.9)

        // Open the export controls using the toolbar shortcut.
        app.navigationBars.buttons["Timeline & export"].tap()
        let save = app.buttons["studio.saveArtwork"]
        for _ in 0..<3 where !save.isHittable { app.swipeUp() }
        XCTAssertTrue(save.isHittable)
        save.tap()
        XCTAssertTrue(app.staticTexts["Saved to gallery."].waitForExistence(timeout: 10))

        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["gallery.continueEditing"].waitForExistence(timeout: 5))
    }

    private static func writeSampleImage() throws -> String {
        let size = CGSize(width: 320, height: 240)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor.systemTeal.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor.systemOrange.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 80, y: 40, width: 160, height: 160))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("glyphcanvas-uitest.png")
        try XCTUnwrap(image.pngData()).write(to: url)
        return url.path
    }

    @MainActor
    func testHapticPreferencePersists() {
        let app = XCUIApplication()
        app.launch()

        openPreferences(in: app)
        let toggle = app.switches["settings.hapticFeedback"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let initialValue = toggle.value as? String
        toggle.tap()
        let changedValue = toggle.value as? String
        XCTAssertNotEqual(initialValue, changedValue)

        app.terminate()
        app.launch()
        openPreferences(in: app)
        XCTAssertEqual(app.switches["settings.hapticFeedback"].value as? String, changedValue)
        app.switches["settings.hapticFeedback"].tap()
    }

    @MainActor
    private func openPreferences(in app: XCUIApplication) {
        app.tabBars.buttons["Settings"].tap()
        let preferences = app.buttons["settings.section.preferences"]
        XCTAssertTrue(preferences.waitForExistence(timeout: 5))
        if !app.switches["settings.hapticFeedback"].exists {
            preferences.tap()
        }
    }
    #endif

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
