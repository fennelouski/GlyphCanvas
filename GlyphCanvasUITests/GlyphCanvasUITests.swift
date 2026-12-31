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

    #if os(macOS)
    @MainActor
    func testWindowsShareTheGalleryWhileKeepingSeparateStudios() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugArtworkLibrary", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["gallery.newMosaic"].waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        let bothEmpty = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 2"),
                                                  object: app.buttons.matching(identifier: "gallery.newMosaic"))
        XCTAssertEqual(XCTWaiter.wait(for: [bothEmpty], timeout: 10), .completed)
        let lion = app.windows.firstMatch.buttons["studio.starter.lion"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true AND enabled == true"),
                                             object: lion)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        lion.click()
        XCTAssertTrue(app.buttons["studio.transport"].waitForExistence(timeout: 15))
        // The other window still has an empty canvas but now sees the populated Gallery.
        XCTAssertTrue(app.buttons["studio.chooseImage"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["gallery.newMosaic"].exists)
    }

    @MainActor
    func testClosingLastWindowQuitsApp() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 5))

        app.typeKey("n", modifierFlags: .command)
        let twoWindows = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 2"), object: app.windows)
        XCTAssertEqual(XCTWaiter.wait(for: [twoWindows], timeout: 5), .completed)

        app.typeKey("w", modifierFlags: .command)
        let oneWindow = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 1"), object: app.windows)
        XCTAssertEqual(XCTWaiter.wait(for: [oneWindow], timeout: 5), .completed)

        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }
    #endif

    #if os(iOS)
    @MainActor
    func testNewMosaicOpensImageSources() {
        let app = XCUIApplication()
        app.launchArguments += ["-debugTab", "gallery", "-debugArtworkLibrary", UUID().uuidString]
        app.launch()
        let newMosaic = app.buttons["gallery.newMosaic"]
        XCTAssertTrue(newMosaic.waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Studio"].exists)
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        newMosaic.tap()

        XCTAssertTrue(app.buttons["Photos"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Files"].exists)
        XCTAssertTrue(app.buttons["Import from URL"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(newMosaic.waitForExistence(timeout: 5))
    }

    @MainActor
    func testFirstPrintComparisonAndOfflineStarter() {
        let app = XCUIApplication()
        let library = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugArtworkLibrary", library]
        app.launch()

        let preview = app.buttons["glyphPreview.compare"]
        let lion = app.buttons["studio.starter.lion"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        XCTAssertTrue(lion.isHittable)
        let comparison = preview.value as? String
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.79))
            .press(forDuration: 0.1, thenDragTo: preview.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.79)))
        XCTAssertNotEqual(preview.value as? String, comparison)
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        lion.tap()

        let transport = app.buttons["studio.transport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 15))
        XCTAssertEqual(transport.label, "Pause encoding")
        transport.tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Home"].tap()
        let latest = app.buttons["gallery.continueEditing"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "gallery.artwork.")).count, 1)
        app.terminate()
        app.launch()
        XCTAssertTrue(latest.waitForExistence(timeout: 10))
    }

    @MainActor
    func testStudioTuneAndSave() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-debugTab", "studio", "-debugLoadImagePath", try Self.writeSampleImage(),
                                "-debugArtworkLibrary", UUID().uuidString]
        app.launch()

        let preview = app.descendants(matching: .any)["studio.artworkPreview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 15))

        let detail = app.sliders.matching(NSPredicate(format: "label BEGINSWITH %@", "Region size")).firstMatch
        let controlEdge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.81))
        let upperEdge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.32))
        for _ in 0..<4 where !detail.isHittable {
            controlEdge.press(forDuration: 0.05, thenDragTo: upperEdge)
        }
        XCTAssertTrue(detail.isHittable, app.debugDescription)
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

    @MainActor
    func testFreshImportStartsEncodingAndStudioOffersPlaybackSpeed() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugTab", "studio", "-debugShowCrop", "YES",
                               "-debugLoadImagePath", try Self.writeSampleImage(), "-debugArtworkLibrary", UUID().uuidString]
        app.launch()

        let create = app.buttons["crop.createMosaic"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()
        let transport = app.buttons["studio.transport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 10))
        XCTAssertEqual(transport.label, "Pause encoding")
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Studio"].isSelected)
        let speed = app.buttons["mosaic.speed"]
        XCTAssertTrue(speed.isHittable)
        speed.tap()
        let speeds = app.descendants(matching: .any)["mosaic.speedChoices"].firstMatch
        XCTAssertTrue(speeds.waitForExistence(timeout: 5))
        speeds.tap()
        let fastest = app.descendants(matching: .any)["128×"].firstMatch
        XCTAssertTrue(fastest.waitForExistence(timeout: 5))
        fastest.tap()
        app.buttons["Done"].tap()
        XCTAssertEqual(speed.value as? String, "128×")
        let firstCanvas = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        firstCanvas.name = "First Studio import and speed control"
        firstCanvas.lifetime = .keepAlways
        add(firstCanvas)

        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "studio", "-glyphCanvas.mosaicSpeed", "0.5"]
        app.launch()
        let playing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label == %@", "Pause playback"),
                                                object: transport)
        XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 8), .completed)
        XCTAssertTrue(speed.isHittable)
        speed.tap()
        let durations = app.descendants(matching: .any)["mosaic.durationChoices"].firstMatch
        XCTAssertTrue(durations.waitForExistence(timeout: 5))
        durations.tap()
        let longer = app.descendants(matching: .any)["30 sec"].firstMatch
        XCTAssertTrue(longer.waitForExistence(timeout: 5))
        longer.tap()
        let firstHandle = app.descendants(matching: .any)["mosaic.curve.first"].firstMatch
        let secondHandle = app.descendants(matching: .any)["mosaic.curve.second"].firstMatch
        let chart = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        chart.name = "Coverage curve controls"
        chart.lifetime = .keepAlways
        add(chart)
        XCTAssertTrue(firstHandle.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(secondHandle.exists)
        let easing = app.switches["mosaic.easing"]
        if easing.value as? String == "1" {
            easing.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        let start = firstHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let before = firstHandle.value as? String
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -20, dy: 14)))
        XCTAssertNotEqual(firstHandle.value as? String, before)
        let end = secondHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let priorEnd = secondHandle.value as? String
        end.press(forDuration: 0.05, thenDragTo: end.withOffset(CGVector(dx: 22, dy: -10)))
        XCTAssertNotEqual(secondHandle.value as? String, priorEnd)
        if easing.value as? String == "0" {
            easing.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        let eased = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: easing)
        XCTAssertEqual(XCTWaiter.wait(for: [eased], timeout: 3), .completed)
        let preview = app.buttons["mosaic.playPreview"]
        for _ in 0..<2 where !preview.isHittable { app.swipeUp() }
        preview.tap()
        let previewPlaying = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Pause playback"),
                                                       object: transport)
        XCTAssertEqual(XCTWaiter.wait(for: [previewPlaying], timeout: 6), .completed)
    }

    @MainActor
    func testFastRevealHoldsUntilTheSelectedDurationEnds() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "detail",
                               "-glyphCanvas.mosaicSpeed", "128", "-glyphCanvas.mosaicDuration", "3"]
        app.launch()
        let timeline = app.sliders["artwork.timeline"]
        let replay = app.buttons["artwork.replay"]
        XCTAssertTrue(timeline.waitForExistence(timeout: 8))
        timeline.adjust(toNormalizedSliderPosition: 0)
        replay.tap()
        XCTAssertEqual(replay.label, "Pause playback")
        XCTAssertNotEqual(timeline.value as? String, "100%")
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Restart animation"), object: replay)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 6), .completed)
    }

    @MainActor
    func testStudioPreviewFloatsAndCanBeDraggedAndExpanded() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "studio"]
        app.launch()
        let canvas = app.descendants(matching: .any)["studio.artworkPreview"].firstMatch
        let floating = app.buttons["studio.floatingPreview"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 8))
        XCTAssertFalse(floating.exists)
        let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.79))
        let upper = app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.27))
        for _ in 0..<3 where !floating.exists { lower.press(forDuration: 0.05, thenDragTo: upper) }
        let scrolled = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        scrolled.name = "Studio with floating preview"
        scrolled.lifetime = .keepAlways
        add(scrolled)
        XCTAssertTrue(floating.waitForExistence(timeout: 4))
        XCTAssertLessThan(floating.frame.width, app.frame.width * 0.5)
        let originalPosition = floating.frame.midX
        let destination = app.coordinate(withNormalizedOffset: CGVector(dx: 0.14, dy: 0.62))
        floating.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: destination)
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in floating.frame.midX < originalPosition }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 4), .completed)
        floating.tap()
        let expanded = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: floating)
        XCTAssertEqual(XCTWaiter.wait(for: [expanded], timeout: 4), .completed)
        XCTAssertTrue(canvas.isHittable)
    }

    @MainActor
    func testWideStudioKeepsPreviewAndTransportVisibleWhileEditing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "studio",
                               "-debugArtworkLibrary", UUID().uuidString]
        app.launch()
        try XCTSkipUnless(app.frame.width >= 760, "Requires a wide Studio window")

        let canvas = app.descendants(matching: .any)["studio.artworkPreview"].firstMatch
        let transport = app.buttons["studio.transport"]
        let controls = app.scrollViews["studio.controlsScroll"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 12))
        XCTAssertTrue(controls.exists)
        XCTAssertTrue(transport.isHittable)
        if app.frame.height > app.frame.width {
            XCTAssertLessThanOrEqual(canvas.frame.maxY, controls.frame.minY)
        } else {
            XCTAssertLessThanOrEqual(canvas.frame.maxX, controls.frame.minX)
        }
        let canvasFrame = canvas.frame

        let slider = app.sliders["Region size"]
        XCTAssertTrue(slider.isHittable)
        let initialValue = slider.value as? String
        slider.adjust(toNormalizedSliderPosition: 0.85)
        XCTAssertNotEqual(slider.value as? String, initialValue)

        controls.swipeUp()
        let review = controls.buttons["Timeline & export"].firstMatch
        XCTAssertTrue(review.isHittable)
        review.tap()
        XCTAssertEqual(review.value as? String, "Expanded")
        XCTAssertEqual(canvas.frame, canvasFrame)
        XCTAssertTrue(transport.isHittable)
        XCTAssertFalse(app.buttons["studio.floatingPreview"].exists)
    }

    @MainActor
    func testArtworkDetailFitsReplayComparisonAndSizingOnOneScreen() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "detail", "-glyphCanvas.mosaicSpeed", "0.5"]
        app.launch()

        let replay = app.buttons["artwork.replay"]
        let timeline = app.sliders["artwork.timeline"]
        let compare = app.buttons["artwork.compare"]
        let glyphSize = app.sliders["artwork.glyphSize"]
        let studio = app.buttons["artwork.edit"]
        XCTAssertTrue(replay.waitForExistence(timeout: 8))
        for control in [replay, timeline, compare, glyphSize, studio, app.buttons["artwork.export"]] {
            XCTAssertTrue(control.isHittable, "\(control.identifier) should be visible without scrolling")
        }

        timeline.adjust(toNormalizedSliderPosition: 0.35)
        XCTAssertEqual(replay.label, "Resume playback")
        replay.tap()
        XCTAssertEqual(replay.label, "Pause playback")

        compare.tap()
        let canvas = app.descendants(matching: .any)["artwork.comparisonCanvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let oldReveal = canvas.value as? String
        let middle = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let right = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5))
        middle.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertNotEqual(canvas.value as? String, oldReveal)

        let originalSize = glyphSize.value as? String
        glyphSize.adjust(toNormalizedSliderPosition: 0.9)
        XCTAssertNotEqual(glyphSize.value as? String, originalSize)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Combined artwork view"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        studio.tap()
        XCTAssertTrue(app.navigationBars["Studio"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["studio.artworkPreview"].firstMatch.waitForExistence(timeout: 12))
    }

    @MainActor
    func testArtworkRespondsToTapsPinchAndLongPress() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "detail", "-glyphCanvas.mosaicSpeed", "0.5"]
        app.launch()

        let canvas = app.descendants(matching: .any)["artwork.mosaicCanvas"].firstMatch
        let replay = app.buttons["artwork.replay"]
        let zoom = app.buttons["artwork.zoom"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 8))
        let center = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.45))
        func waitForLabel(_ element: XCUIElement, _ label: String) {
            let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 2.0), .completed, "Expected \(label), got \(element.label)")
        }

        app.sliders["artwork.timeline"].adjust(toNormalizedSliderPosition: 0.15)
        XCTAssertEqual(replay.label, "Resume playback")
        center.tap()
        waitForLabel(replay, "Pause playback")
        center.tap()
        waitForLabel(replay, "Resume playback")

        center.doubleTap()
        waitForLabel(zoom, "Fit artwork")
        XCTAssertEqual(zoom.value as? String, "200%")
        XCTAssertEqual(replay.label, "Resume playback", "Double-tap should only change zoom")
        center.doubleTap()
        waitForLabel(zoom, "Zoom in")

        canvas.pinch(withScale: 1.65, velocity: 2)
        waitForLabel(zoom, "Fit artwork")
        let beforePan = XCUIScreen.main.screenshot().pngRepresentation
        center.press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.70, dy: 0.46)))
        XCTAssertNotEqual(XCUIScreen.main.screenshot().pngRepresentation, beforePan)
        zoom.tap()
        XCTAssertEqual(zoom.label, "Zoom in")

        center.press(forDuration: 0.9)
        let compare = app.buttons.matching(NSPredicate(
            format: "label == %@ AND identifier != %@", "Compare with source", "artwork.compare"
        )).firstMatch
        XCTAssertTrue(compare.waitForExistence(timeout: 5), app.debugDescription)
        compare.tap()
        XCTAssertTrue(app.descendants(matching: .any)["artwork.comparisonCanvas"].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testHomeArtworkPressOpensPlayingPreviewAndActions() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "gallery",
                               "-debugArtworkLibrary", UUID().uuidString, "-glyphCanvas.mosaicSpeed", "1",
                               "-glyphCanvas.mosaicDuration", "10"]
        app.launch()

        let artwork = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "gallery.artwork.")).firstMatch
        XCTAssertTrue(artwork.waitForExistence(timeout: 12))
        let tile = app.buttons[artwork.identifier]
        let rename = app.buttons["Rename"]
        let share = app.buttons["Share"]
        let move = app.buttons["Move to Folder"]
        let delete = app.buttons["Delete"]

        tile.press(forDuration: 0.7)
        XCTAssertTrue(rename.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(share.exists)
        XCTAssertTrue(move.exists)
        XCTAssertTrue(delete.exists)
        XCTAssertTrue(app.buttons["Favorite"].exists)
        XCTAssertTrue(app.buttons.matching(identifier: "Continue editing").allElementsBoundByIndex.contains { $0.isHittable })

        let firstFrame = XCUIScreen.main.screenshot()
        let replay = XCTAttachment(screenshot: firstFrame)
        replay.name = "Home hold preview at start"
        replay.lifetime = .keepAlways
        add(replay)
        let changes = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            XCUIScreen.main.screenshot().pngRepresentation != firstFrame.pngRepresentation
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changes], timeout: 4), .completed)

        share.tap()
        XCTAssertTrue(app.buttons["GIF"].waitForExistence(timeout: 5))
        let original = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Original")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        original.tap()
        let shareFile = app.buttons["artworkExport.share"]
        XCTAssertTrue(shareFile.waitForExistence(timeout: 10))
        shareFile.tap()
        XCTAssertTrue(app.otherElements["ShareSheet.RemoteContainerView"].waitForExistence(timeout: 15))

        app.terminate()
        app.launch()
        tile.press(forDuration: 0.7)
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        rename.tap()
        let field = app.textFields["Artwork name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        let oldName = try XCTUnwrap(field.value as? String)
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldName.count) + "Travel Poster")
        app.navigationBars.buttons["Done"].tap()
        let renamed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "Travel Poster"), object: tile)
        XCTAssertEqual(XCTWaiter.wait(for: [renamed], timeout: 5), .completed, tile.debugDescription)

        tile.press(forDuration: 0.7)
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        move.tap()
        let newFolder = app.buttons["New Folder"]
        XCTAssertTrue(newFolder.waitForExistence(timeout: 5))
        newFolder.tap()
        let folderName = app.textFields["Folder name"]
        XCTAssertTrue(folderName.waitForExistence(timeout: 5))
        folderName.tap()
        folderName.typeText("Trips")
        app.buttons["Done"].tap()
        let folders = app.buttons["gallery.folders"]
        XCTAssertTrue(folders.waitForExistence(timeout: 5))
        folders.tap()
        app.buttons["Trips"].tap()
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "gallery.artwork.")).count, 1)
        XCTAssertTrue(tile.exists)

        tile.press(forDuration: 0.7)
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirmation = app.alerts.firstMatch.exists ? app.alerts.firstMatch : app.sheets.firstMatch
        XCTAssertTrue(confirmation.buttons["Delete"].waitForExistence(timeout: 5), app.debugDescription)
        confirmation.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["No artwork"].waitForExistence(timeout: 5))
        XCTAssertFalse(tile.exists)
    }

    @MainActor
    func testGalleryPreparesPNGAndGIFForSharing() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en-US)", "-debugMarketingScene", "detail"]
        app.launch()

        let export = app.buttons["Export"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 20))
        export.tap()
        let original = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Original")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        original.tap()
        let share = app.buttons["artworkExport.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 15))
        share.tap()
        XCTAssertTrue(app.otherElements["ShareSheet.RemoteContainerView"].waitForExistence(timeout: 15))

        app.terminate()
        app.launch()
        XCTAssertTrue(export.waitForExistence(timeout: 15))
        export.tap()
        app.buttons["GIF"].tap()
        app.buttons["Export GIF"].tap()
        XCTAssertTrue(share.waitForExistence(timeout: 60))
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
        tapTrailingSwitch(toggle, in: app)
        let changedValue = toggle.value as? String
        XCTAssertNotEqual(initialValue, changedValue)

        app.terminate()
        app.launch()
        openPreferences(in: app)
        XCTAssertEqual(app.switches["settings.hapticFeedback"].value as? String, changedValue)
        tapTrailingSwitch(app.switches["settings.hapticFeedback"], in: app)
    }

    @MainActor
    private func tapTrailingSwitch(_ toggle: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<3 where !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.isHittable)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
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
