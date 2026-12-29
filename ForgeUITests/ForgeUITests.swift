import XCTest

@MainActor
final class ForgeUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-forgeTest", "-AppleLocale", "pl_PL", "-AppleLanguages", "(pl)"] + arguments
        app.launch()
        return app
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// First launch, a full workout, its muscle map, then a relaunch to prove it was saved.
    func testLogWorkoutAndRelaunch() {
        var app = launch("-forgeTestReset")
        XCTAssertTrue(app.staticTexts["Witaj w FORGE"].waitForExistence(timeout: 20))
        shot("01-onboarding")
        app.buttons["Pomiń"].tap()

        app.buttons["startWorkout"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyciskanie na maszynie'")).firstMatch
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Wyciskanie na maszynie")
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        app.buttons["addPicked"].tap()

        let weight = app.textFields["weight"].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        weight.typeText("60")
        let reps = app.textFields["reps"].firstMatch
        reps.tap()
        reps.typeText("12")
        app.buttons["Gotowe"].firstMatch.tap()
        app.buttons["complete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Pomiń"].waitForExistence(timeout: 3), "Rest timer should start")
        shot("02-active-workout")

        // Minimise the workout, look around and come back.
        app.buttons["Zwiń trening"].tap()
        let bar = app.buttons["Trwa trening. Wróć do niego."].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        sleep(1)
        shot("04-minimised")
        bar.tap()

        app.buttons["Zakończ"].tap()
        app.buttons["Zakończ i zapisz"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
        sleep(2)
        shot("03-summary")
        app.buttons["Gotowe"].firstMatch.tap()

        app.terminate()
        app = launch()
        app.tabBars.buttons["Trening"].tap()
        XCTAssertTrue(app.staticTexts["1 trening"].waitForExistence(timeout: 10), "The workout must survive a relaunch")
    }

    /// Light theme with accessibility-sized text: nothing may be cut off or unreachable.
    func testLightThemeWithLargeText() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestLight", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        sleep(1)
        shot("30-large-home")
        app.tabBars.buttons["Trening"].tap()
        shot("31-large-training")
        app.buttons["Rozpocznij trening"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Brzuszki'")).firstMatch
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        app.buttons["addPicked"].tap()
        XCTAssertTrue(app.textFields["reps"].firstMatch.waitForExistence(timeout: 5))
        shot("32-large-workout")
        // Ticking an empty set repeats last time's result.
        app.buttons["complete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Zakończ"].isEnabled)
    }

    func testScreensWithSampleData() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.staticTexts["Ten tydzień"].waitForExistence(timeout: 20))
        sleep(1)
        shot("10-home")
        app.swipeUp()
        shot("11-home-lower")

        app.tabBars.buttons["Trening"].tap()
        shot("12-training")
        app.buttons["Mapa mięśni"].firstMatch.tap()
        app.buttons["Poprzedni tydzień"].tap()
        sleep(1)
        shot("13-week-map")
        // Tap the left chest muscle on the front figure.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.235, dy: 0.355)).tap()
        XCTAssertTrue(app.buttons["Zamknij"].waitForExistence(timeout: 5), "Tapping a muscle must open its details")
        sleep(1)
        shot("14-muscle-detail")
        app.buttons["Zamknij"].tap()

        app.tabBars.buttons["Postępy"].tap()
        sleep(1)
        shot("15-progress-body")
        app.buttons["Siła"].tap()
        sleep(1)
        shot("16-progress-strength")
        app.segmentedControls.buttons["Trening"].tap()
        sleep(1)
        shot("17-progress-training")

        app.tabBars.buttons["Dieta"].tap()
        sleep(1)
        shot("18-nutrition")
        app.tabBars.buttons["Profil"].tap()
        shot("19-profile")
        app.staticTexts["Suplementy"].tap()
        sleep(1)
        shot("20-supplements")
    }
}
