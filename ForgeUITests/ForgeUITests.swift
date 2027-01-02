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

    /// A busy Mac sometimes misses the first tap, and typing without a keyboard fails.
    private func enter(_ text: String, into field: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<3 {
            field.tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 10) { break }
        }
        field.typeText(text)
    }

    /// Scrolls down to something. A lazy list only knows what is near the screen.
    private func reach(_ element: XCUIElement, _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "Not found: \(element)", file: file, line: line)
    }

    private func shot(_ name: String) {
        // While a film runs, a still pause instead: a screenshot freezes the picture.
        if ProcessInfo.processInfo.environment["FILM"] != nil { sleep(3); return }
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
        enter("Wyciskanie na maszynie", into: search, app)
        // A busy Mac types slowly, and the exercise shows up only with the whole name.
        XCTAssertTrue(press.waitForExistence(timeout: 30))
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
        let advice = app.staticTexts["Zalecenia"]
        for _ in 0..<4 where !advice.isHittable { app.swipeUp() }
        XCTAssertTrue(advice.isHittable, "Recommendations must follow a workout")
        app.swipeUp()
        sleep(1)
        shot("05-advice")
        app.buttons["Gotowe"].firstMatch.tap()

        app.terminate()
        app = launch()
        app.tabBars.buttons["Trening"].tap()
        reach(app.staticTexts["1 trening"], app)
        XCTAssertTrue(app.staticTexts["1 trening"].exists, "The workout must survive a relaunch")
    }

    /// The light effects of 0.7.0: they must not cover or block anything, and one switch turns them off.
    func testLightEffects() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestGoal")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.buttons["startWorkout"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        enter("Wyciskanie na maszynie", into: search, app)
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyciskanie na maszynie'")).firstMatch
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        app.buttons["addPicked"].tap()
        let weight = app.textFields["weight"].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        // Heavy enough for a record in any sample.
        weight.tap()
        weight.press(forDuration: 1.2)
        if app.menuItems["Zaznacz wszystko"].waitForExistence(timeout: 2) { app.menuItems["Zaznacz wszystko"].tap() }
        weight.typeText("199")
        let reps = app.textFields["reps"].firstMatch
        reps.tap()
        reps.typeText("12")
        app.buttons["Gotowe"].firstMatch.tap()
        let ticks = app.buttons.matching(identifier: "complete")
        let count = ticks.count
        for n in 0..<count { ticks.element(boundBy: n).tap() }
        shot("95-light-set")

        // Down to a few seconds of rest.
        XCTAssertTrue(app.buttons["Pomiń"].waitForExistence(timeout: 3))
        for _ in 0..<5 { app.buttons["−15 s"].tap() }
        // Hands off while it runs out: a screenshot on a slow Mac holds the app up for seconds.
        sleep(8)
        shot("96-light-rest-0")
        sleep(12)
        shot("96-light-rest-1")

        app.buttons["Zakończ"].tap()
        let save = app.buttons["Zakończ i zapisz"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
        sleep(3)
        shot("97-light-map")
        let records = app.staticTexts["Nowe rekordy"]
        for _ in 0..<6 where !(records.exists && records.isHittable) { app.swipeUp() }
        sleep(3)
        shot("98-light-record")
        app.buttons["Gotowe"].firstMatch.tap()
        // This workout reaches the weekly goal.
        sleep(5)
        shot("98-light-week")

        app.tabBars.buttons["Postępy"].tap()
        app.buttons["page-Siła"].tap()
        sleep(3)
        shot("98-light-chart")

        // Copying the day onto itself doubles it, which passes the protein goal.
        app.tabBars.buttons["Dieta"].tap()
        app.buttons["Kopiuj cały dzień"].tap()
        let copy = app.buttons["Kopiuj"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.tap()
        XCTAssertTrue(app.buttons["undo"].waitForExistence(timeout: 5))
        sleep(3)
        shot("98-light-food")
        app.tabBars.buttons["Profil"].tap()
        let settings = app.descendants(matching: .any)["lightEffects"].firstMatch
        for _ in 0..<5 where !(settings.exists && settings.isHittable) { app.swipeUp() }
        settings.tap()
        let off = app.segmentedControls.buttons["Wyłączone"], full = app.segmentedControls.buttons["Pełne"]
        XCTAssertTrue(full.waitForExistence(timeout: 5))
        XCTAssertTrue(full.isSelected, "The effects start switched on")
        sleep(2)
        shot("99-light-settings")
        off.tap()
        XCTAssertTrue(off.isSelected)
        sleep(1)
        shot("99-light-switch")

        // Without any light a set is ticked just the same.
        app.tabBars.buttons["Start"].tap()
        for _ in 0..<4 where !app.buttons["startWorkout"].isHittable { app.swipeDown() }
        app.buttons["startWorkout"].tap()
        app.buttons["Dodaj ćwiczenie"].firstMatch.tap()
        let again = app.buttons.matching(NSPredicate(format: "label CONTAINS ' kg × '")).firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 10))
        again.tap()
        app.buttons["addPicked"].tap()
        XCTAssertTrue(app.buttons["Odhacz serię 1"].waitForExistence(timeout: 5))
        app.buttons["Odhacz serię 1"].tap()
        XCTAssertTrue(app.buttons["Seria 1 wykonana"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Odhacz serię 2"].exists, "The next set opens at once")
    }

    /// Cardio with time and distance, next to a machine, and exercises that have to show up at once.
    func testCardio() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        let start = app.buttons["startWorkout"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()
        for (n, text, name) in [(0, "seated triceps press", "na triceps na maszynie"), (1, "bieżnia", "Bieżnia")] {
            let add = app.buttons["Dodaj ćwiczenie"].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 5))
            for _ in 0..<4 where !add.isHittable { app.swipeUp() }
            add.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            enter(text, into: search, app)
            let row = app.buttons.containing(NSPredicate(format: "label CONTAINS '\(name)'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 30), name)
            if n == 1 { shot("90-cardio-search") }
            row.tap()
            app.buttons["addPicked"].tap()
            // Without leaving the workout: this is what used to come late.
            XCTAssertTrue(app.textFields[n == 0 ? "weight" : "minutes"].firstMatch.waitForExistence(timeout: 5), "\(name) must show up at once")
        }
        let minutes = app.textFields["minutes"].firstMatch, distance = app.textFields["distance"].firstMatch
        for _ in 0..<4 where !minutes.isHittable { app.swipeUp() }
        enter("20", into: minutes, app)
        enter("3,5", into: distance, app)
        app.buttons["Gotowe"].firstMatch.tap()
        shot("91-cardio")
        app.buttons.matching(identifier: "complete").allElementsBoundByIndex.last?.tap()
        app.buttons["Zakończ"].tap()
        app.buttons["Zakończ i zapisz"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
        let tile = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '3,5 km'")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "The distance must be in the summary")
        for _ in 0..<3 where !tile.isHittable { app.swipeUp() }
        sleep(1)
        shot("92-cardio-summary")
    }

    /// The heart on the start screen, the stopwatch, and what they do to the week.
    func testCardioTimer() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        let heart = app.descendants(matching: .any)["heart"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 20))
        XCTAssertEqual(heart.label, "Serce wypełnione w 0 procentach")
        shot("90-heart-empty")
        app.buttons["Dodaj ze zrzutu ekranu"].firstMatch.tap()
        XCTAssertTrue(app.buttons["addCardio"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["addCardio"].isEnabled, "Nothing to add yet")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rodzaj'")).firstMatch.tap()
        app.buttons["Bieg w terenie"].firstMatch.tap()
        enter("50", into: app.textFields["Czas"].firstMatch, app)
        // The next field may be behind the keyboard's bar.
        app.buttons["Gotowe"].firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        enter("8,2", into: app.textFields["Dystans"].firstMatch, app)
        app.buttons["Gotowe"].firstMatch.tap()
        shot("91-heart-import")
        app.buttons["addCardio"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'heart' AND label CONTAINS '55'")).firstMatch.waitForExistence(timeout: 10), "50 of 90 minutes")
        sleep(2)
        shot("92-heart-tile")
        app.buttons["cardioCard"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Cardio w tym tygodniu"].waitForExistence(timeout: 5))
        sleep(2)
        shot("93-heart-week")
        let start = app.buttons["Zacznij cardio"].firstMatch
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        start.tap()
        let bike = app.buttons["Rower stacjonarny"].firstMatch
        XCTAssertTrue(bike.waitForExistence(timeout: 5))
        for _ in 0..<3 where !bike.isHittable { app.collectionViews.firstMatch.swipeUp() }
        bike.tap()
        XCTAssertTrue(app.buttons["timerPause"].waitForExistence(timeout: 10))
        sleep(2)
        shot("94-stopwatch")
        app.buttons["timerPause"].tap()
        XCTAssertTrue(app.buttons["Wznów"].waitForExistence(timeout: 5))
        app.buttons["timerFinish"].tap()
        let distance = app.alerts.textFields.firstMatch
        XCTAssertTrue(distance.waitForExistence(timeout: 5))
        distance.typeText("3,5")
        app.alerts.buttons["Zapisz"].tap()
        XCTAssertTrue(app.buttons["Seria 1 wykonana"].waitForExistence(timeout: 5), "The stopwatch ticks the set")
        shot("95-stopwatch-set")
        app.buttons["Zakończ"].tap()
        app.buttons["Zakończ i zapisz"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
    }

    /// Recent exercises, equipment, warm-up, a taken machine, the review and a goal.
    func testEasierWorkout() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.buttons["startWorkout"].tap()
        XCTAssertTrue(app.buttons["Dodaj ćwiczenie"].waitForExistence(timeout: 5))
        app.buttons["Dodaj ćwiczenie"].tap()
        XCTAssertTrue(app.staticTexts["Ostatnio robione"].waitForExistence(timeout: 10))
        shot("100-picker")
        app.buttons["Sztanga"].firstMatch.tap()
        sleep(1)
        shot("101-picker-barbell")
        // The sample never trained with a barbell, so nothing recent is left. It did use machines.
        XCTAssertFalse(app.staticTexts["Ostatnio robione"].exists)
        app.buttons["Maszyna"].firstMatch.tap()
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS ' × '")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), "A recent exercise on a machine")
        first.tap()
        app.buttons["addPicked"].tap()

        let warm = app.buttons["addWarmUp"].firstMatch
        XCTAssertTrue(warm.waitForExistence(timeout: 5))
        shot("102-warm-up-button")
        warm.tap()
        XCTAssertTrue(app.buttons["Rozgrzewka, opcje"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(warm.exists)
        shot("103-warm-up")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Opcje ćwiczenia'")).firstMatch.tap()
        app.buttons["Zamień"].firstMatch.tap()
        let option = app.buttons["swapFor"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        shot("104-swap")
        option.tap()
        let reps = app.textFields["reps"].firstMatch
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        sleep(1)
        shot("105-swapped")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Opcje ćwiczenia'")).count, 1, "The untouched one is gone")
        let weight = app.textFields["weight"].firstMatch
        if weight.exists, weight.value as? String == "" || weight.value as? String == "0" { enter("40", into: weight, app) }
        enter("9", into: reps, app)
        app.buttons["Gotowe"].firstMatch.tap()
        app.buttons["complete"].firstMatch.tap()
        app.buttons["Zakończ"].tap()
        app.buttons["Zakończ i zapisz"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
        app.buttons["Gotowe"].firstMatch.tap()

        // A past workout of the sample has everything to compare with.
        app.tabBars.buttons["Trening"].tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Nogi'")).firstMatch
        reach(row, app)
        row.tap()
        let summary = app.staticTexts["reviewSummary"].firstMatch
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<6 where !(summary.exists && summary.isHittable) { app.swipeUp() }
        XCTAssertTrue(summary.isHittable)
        shot("106-review")
        app.swipeUp()
        shot("107-fatigue")
    }

    /// Why a lift stands still, the change map, the levels, the crew and the picture.
    func testProgressHelp() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestMore")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Postępy"].tap()
        app.buttons["changeMap"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Praca"].waitForExistence(timeout: 10))
        sleep(1)
        shot("110-change-map")
        app.swipeUp()
        shot("111-change-map-body")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["page-Siła"].tap()
        XCTAssertTrue(app.buttons["partLevels"].firstMatch.waitForExistence(timeout: 10))
        shot("112-strength")
        app.buttons["partLevels"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["partLevel"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        shot("113-levels")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["page-Trening"].tap()
        let crew = app.buttons["crew"].firstMatch
        for _ in 0..<4 where !(crew.exists && crew.isHittable) { app.swipeUp() }
        crew.tap()
        app.buttons["crewName"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Test")
        app.alerts.buttons["Zapisz"].tap()
        XCTAssertTrue(app.buttons["sendWeek"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "leagueRow").allElementsBoundByIndex.filter { $0.label.contains("pkt") }.isEmpty, false)
        shot("114-crew")
        app.swipeUp()
        shot("115-league")

        // From the library to the reason in one tap more.
        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["Ćwiczenia"].firstMatch, app)
        app.buttons["Ćwiczenia"].firstMatch.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        enter("wyciskanie sztangi", into: search, app)
        let bench = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyciskanie sztangi leżąc'")).firstMatch
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        bench.tap()
        let why = app.buttons["whyStalled"].firstMatch
        // On the Macs of GitHub the moving figure takes all the time there is, and swipes get lost. A still one leaves room for them.
        let title = app.staticTexts["Barbell Bench Press"].firstMatch, pause = app.buttons["animationPlayPause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 20))
        pause.tap()
        XCTAssertTrue(app.buttons["Odtwórz animację"].waitForExistence(timeout: 5))
        let place = title.frame.minY
        app.descendants(matching: .any)["exerciseAnimation"].firstMatch.swipeUp()
        XCTAssertTrue(!title.exists || title.frame.minY < place, "The page scrolls when the finger is on the figure")
        for _ in 0..<8 where !(why.exists && why.isHittable) { app.swipeUp() }
        XCTAssertTrue(why.isHittable, "A lift that stands still offers the reason")
        shot("116-why-link")
        why.tap()
        XCTAssertTrue(app.buttons["setSuggestedRest"].waitForExistence(timeout: 5))
        shot("117-why")
        app.buttons["setSuggestedRest"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Przerwa ustawiona'")).firstMatch.waitForExistence(timeout: 5))
        shot("118-rest-set")
    }

    /// The gym, plates, another machine, a ready plan, and the picture after the workout.
    func testGymPlatesAndPlans() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestMore")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Profil"].tap()
        app.descendants(matching: .any)["gym"].firstMatch.tap()
        app.buttons["addGym"].tap()
        app.alerts.buttons["Zapisz"].tap()
        let cable = app.switches["gym-cable"].firstMatch
        XCTAssertTrue(cable.waitForExistence(timeout: 5))
        cable.switches.firstMatch.exists ? cable.switches.firstMatch.tap() : cable.tap()
        shot("120-gym")

        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["Plan treningowy"].firstMatch, app)
        app.buttons["Plan treningowy"].firstMatch.tap()
        app.buttons["readyPlans"].tap()
        XCTAssertTrue(app.buttons["readyPlan"].firstMatch.waitForExistence(timeout: 5))
        shot("121-ready-plans")
        app.buttons["readyPlan"].firstMatch.tap()
        let add = app.buttons["addReadyPlan"]
        XCTAssertTrue(app.staticTexts["Maszyny A"].waitForExistence(timeout: 5))
        shot("122-ready-plan")
        for _ in 0..<6 where !(add.exists && add.isHittable) { app.swipeUp() }
        shot("123-plan-fitted")
        add.tap()
        XCTAssertTrue(app.staticTexts["Maszyny B"].waitForExistence(timeout: 5), "The days are in the user's plan")
        app.navigationBars.buttons.firstMatch.tap()

        reach(app.buttons["Rozpocznij trening"], app)
        app.buttons["Rozpocznij trening"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        XCTAssertTrue(app.staticTexts["Ostatnio robione"].waitForExistence(timeout: 10))
        shot("124-picker-gym")
        for part in ["Wyciskanie sztangi", "Prostowanie nóg"] {
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS ' × '", part)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), part)
            row.tap()
        }
        app.buttons["addPicked"].tap()
        let plates = app.buttons["plates"].firstMatch
        XCTAssertTrue(plates.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "plates").count, 1, "Only at the barbell")
        plates.tap()
        XCTAssertTrue(app.staticTexts["Na każdą stronę"].waitForExistence(timeout: 5))
        shot("125-plates")
        app.buttons["Zamknij"].firstMatch.tap()
        // A tap while the sheet still slides away is lost.
        XCTAssertTrue(app.staticTexts["Na każdą stronę"].waitForNonExistence(timeout: 10))
        sleep(1)

        // Only the exercise that is being done is open.
        let folded = app.buttons.matching(NSPredicate(format: "identifier == 'openExercise' AND label BEGINSWITH 'Prostowanie'")).firstMatch
        reach(folded, app)
        folded.tap()
        let options = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Opcje ćwiczenia Prostowanie'")).firstMatch
        if !options.waitForExistence(timeout: 5) {
            folded.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.3)
            XCTFail("One tap must open the exercise. After a second, longer one it is \(options.waitForExistence(timeout: 5) ? "open" : "still folded")")
        }
        for _ in 0..<5 where !(options.exists && options.isHittable) { app.swipeUp(velocity: .slow) }
        options.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maszyna: '")).firstMatch.tap()
        app.buttons["Hammer Strength"].firstMatch.tap()
        let hint = app.buttons["machineHint"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        shot("126-machine-hint")
        hint.tap()
        XCTAssertTrue(app.buttons["useTranslation"].waitForExistence(timeout: 5))
        shot("127-translator")
        app.buttons["useTranslation"].tap()
        let reps = app.textFields["reps"].firstMatch
        for _ in 0..<3 where !(reps.exists && reps.isHittable) { app.swipeDown() }
        enter("8", into: reps, app)
        app.buttons["Gotowe"].firstMatch.tap()
        app.buttons["complete"].firstMatch.tap()
        app.buttons["Zakończ"].tap()
        app.buttons["Zakończ i zapisz"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
        let share = app.buttons["sharePicture"]
        for _ in 0..<4 where !(share.exists && share.isHittable) { app.swipeUp() }
        share.tap()
        XCTAssertTrue(app.images["sharePreview"].waitForExistence(timeout: 10))
        shot("128-picture")
        let weights = app.switches["shareWeights"].firstMatch
        for _ in 0..<3 where !weights.isHittable { app.swipeUp() }
        weights.switches.firstMatch.exists ? weights.switches.firstMatch.tap() : weights.tap()
        sleep(1)
        app.swipeDown()
        shot("129-picture-weights")
        XCTAssertTrue(app.buttons["sendPicture"].exists)
    }

    /// Cards that grow into their screen, numbers that follow a set, and the start screen that arranges itself.
    func testMotion() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        sleep(1)
        shot("140-start")
        let heart = app.buttons["cardioCard"].firstMatch
        for _ in 0..<5 where !(heart.exists && heart.isHittable) { app.swipeUp(velocity: .slow) }
        heart.tap()
        XCTAssertTrue(app.descendants(matching: .any)["startCardio"].firstMatch.waitForExistence(timeout: 5))
        shot("141-heart-open")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(heart.waitForExistence(timeout: 5))
        for _ in 0..<5 where !app.buttons["startWorkout"].isHittable { app.swipeDown() }

        app.buttons["startWorkout"].tap()
        app.buttons["Dodaj ćwiczenie"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS ' kg × '")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        app.buttons["addPicked"].tap()
        for n in 0..<2 {
            // Only the next set is open.
            let reps = app.textFields["reps"].firstMatch
            XCTAssertTrue(reps.waitForExistence(timeout: 5))
            enter("10", into: reps, app)
            app.buttons["Gotowe"].firstMatch.tap()
            app.buttons.matching(identifier: "complete").element(boundBy: n).tap()
            XCTAssertTrue(app.descendants(matching: .any)["liveVolume"].firstMatch.waitForExistence(timeout: 5))
            sleep(1)
            shot("14\(2 + n)-volume")
        }
        app.buttons["Zakończ"].tap()
        app.buttons["Zakończ i zapisz"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
        app.buttons["Gotowe"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'po treningu'")).firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        shot("144-after-workout")
    }

    /// The frame over the camera, and the product after a code. The camera itself needs a phone.
    func testScannerFrame() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestFood", "-forgeTestCamera")
        app.tabBars.buttons["Dieta"].tap()
        app.buttons["Dodaj jedzenie"].firstMatch.tap()
        app.buttons["Skanuj kod kreskowy"].tap()
        let camera = app.descendants(matching: .any)["testCamera"].firstMatch
        XCTAssertTrue(camera.waitForExistence(timeout: 10))
        shot("133-scanner")
        app.buttons["Włącz latarkę"].tap()
        shot("134-scanner-light")
        camera.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        shot("135-scanner-found")
        XCTAssertTrue(app.buttons["logProduct"].waitForExistence(timeout: 5))
    }

    /// A Strong file: review, a missing unit, saving, and taking it back.
    func testImportHistory() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestImport")
        app.tabBars.buttons["Profil"].tap()
        let row = app.staticTexts["Eksport i kopia danych"].firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        app.buttons["importHistory"].tap()
        let now = app.buttons["importNow"]
        XCTAssertTrue(app.descendants(matching: .any)["importUnit"].firstMatch.waitForExistence(timeout: 10))
        shot("130-import")
        app.descendants(matching: .any)["importUnit"].firstMatch.tap()
        app.buttons["kg"].firstMatch.tap()
        sleep(1)
        for _ in 0..<5 where !(now.exists && now.isHittable) { app.swipeUp() }
        XCTAssertTrue(now.isEnabled)
        shot("131-import-ready")
        now.tap()
        XCTAssertTrue(app.descendants(matching: .any)["importDone"].firstMatch.waitForExistence(timeout: 30))
        shot("132-import-done")
        app.buttons["undoImport"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["importUndone"].firstMatch.waitForExistence(timeout: 30))
    }

    /// The goal of an exercise, from its page in the library.
    func testLiftGoal() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.buttons["startWorkout"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let press = app.buttons.matching(NSPredicate(format: "label CONTAINS ' kg × '")).firstMatch
        XCTAssertTrue(press.waitForExistence(timeout: 10))
        press.tap()
        app.buttons["addPicked"].tap()
        let info = app.buttons.matching(NSPredicate(format: "label CONTAINS ','")).firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        info.tap()
        let set = app.buttons["setLiftGoal"].firstMatch
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        set.tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("150")
        app.alerts.buttons["Zapisz"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Brakuje'")).firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        shot("108-goal")
        let chart = app.staticTexts["Postęp"].firstMatch
        for _ in 0..<5 where !chart.isHittable { app.swipeUp() }
        app.swipeUp()
        sleep(2)
        shot("109-goal-chart")
    }

    /// Light theme with accessibility-sized text: nothing may be cut off or unreachable.
    /// A plan day made from a past workout, edited, started, and the countdown outside of the app.
    func testPlan() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestActivity")
        app.tabBars.buttons["Trening"].tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Nogi'")).firstMatch
        reach(row, app)
        row.tap()
        app.buttons["Opcje treningu"].tap()
        app.buttons["Dodaj do planu jako dzień"].tap()
        XCTAssertTrue(app.alerts["Dodano do planu"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        for _ in 0..<3 { app.swipeDown() }
        let start = app.buttons["startPlanDay"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "The next day of the plan must be offered")
        sleep(1)
        shot("60-next-day")

        reach(app.buttons["Plan treningowy"], app)
        app.buttons["Plan treningowy"].tap()
        app.buttons["Dodaj dzień"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        enter("Wyciskanie na maszynie", into: search, app)
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyciskanie na maszynie'")).firstMatch
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        app.buttons["addPicked"].tap()
        XCTAssertTrue(app.steppers["Serie: 3"].waitForExistence(timeout: 5))
        shot("61-plan-day")
        app.buttons["Gotowe"].firstMatch.tap()
        sleep(1)
        shot("62-plan")
        app.navigationBars.buttons.firstMatch.tap()

        for _ in 0..<2 { app.swipeDown() }
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        // The other day is there too, and one tap shows it.
        XCTAssertGreaterThanOrEqual(app.buttons.matching(identifier: "workoutChoice").count, 2)
        start.tap()
        let reps = app.textFields["reps"].firstMatch
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Plan: 3 ×'")).firstMatch.exists)
        reps.tap()
        reps.typeText("12")
        app.buttons["Gotowe"].firstMatch.tap()
        app.buttons["complete"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Pomiń"].waitForExistence(timeout: 3))
        shot("63-plan-workout")
        // What iOS shows of the countdown can only be looked at, not asserted.
        XCUIDevice.shared.press(.home)
        sleep(3)
        shot("64-countdown-outside")
        // The first time, a busy simulator needs a while to start the widget that draws it.
        sleep(20)
        shot("67-countdown-later")
        let island = XCUIApplication(bundleIdentifier: "com.apple.springboard").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03))
        island.press(forDuration: 1.2)
        sleep(1)
        shot("65-countdown-expanded")
        app.activate()
        app.buttons["Zakończ"].tap()
        app.buttons["Zakończ i zapisz"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
        let result = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Pominięte:'")).firstMatch
        for _ in 0..<4 where !result.isHittable { app.swipeUp() }
        XCTAssertTrue(result.isHittable, "The result of the plan must be shown")
        shot("66-plan-result")
    }

    func testLightThemeWithLargeText() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestLight", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        sleep(1)
        shot("30-large-home")
        app.tabBars.buttons["Trening"].tap()
        shot("31-large-training")
        reach(app.buttons["Rozpocznij trening"], app)
        app.buttons["Rozpocznij trening"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Brzuszki'")).firstMatch
        XCTAssertTrue(app.buttons["Nowe ćwiczenie"].waitForExistence(timeout: 5))
        // With large text and the recent exercises on top it lies further down, and a list only knows the rows near the screen.
        for _ in 0..<12 where !(press.exists && press.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(press.isHittable)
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
        reach(app.buttons["Mapa mięśni"].firstMatch, app)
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
        // In the sample weeks every big muscle has one workout. Two of them share a small one, and those are folded since 0.11.
        let small = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mniejsze mięśnie'")).firstMatch
        for _ in 0..<8 where !small.isHittable { app.swipeUp(velocity: .slow) }
        small.tap()
        let frequency = app.buttons.matching(NSPredicate(format: "label CONTAINS ' razy, '")).firstMatch
        for _ in 0..<4 where !frequency.isHittable { app.swipeUp() }
        XCTAssertTrue(frequency.isHittable, "The weekly map must say how often a muscle was trained")
        shot("21-week-frequency")

        app.tabBars.buttons["Postępy"].tap()
        sleep(1)
        shot("15-progress-body")
        app.buttons["page-Siła"].tap()
        sleep(1)
        shot("16-progress-strength")
        app.buttons["page-Trening"].tap()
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

    /// The assistant answers offline, the report and the preferences open, and the gym helpers work.
    func testAssistantAndGymHelpers() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["Zapytaj asystenta"], app)
        app.buttons["Zapytaj asystenta"].tap()
        let neglected = app.buttons["ask-neglected"]
        XCTAssertTrue(neglected.waitForExistence(timeout: 10))
        shot("60-assistant")
        neglected.tap()
        let answer = app.staticTexts["answerSummary"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        sleep(1)
        shot("61-answer")
        let question = app.textFields["question"]
        // Behind the navigation bar it still counts as hittable.
        for _ in 0..<4 where question.frame.minY < 110 { app.swipeDown() }
        question.tap()
        question.typeText("jaka jutro pogoda\n")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Na to nie umiem'")).firstMatch.waitForExistence(timeout: 5), "FORGE must say what it can't answer")
        shot("62-unknown-question")
        let report = app.buttons["Raport tygodnia i miesiąca"]
        for _ in 0..<5 where !report.isHittable { app.swipeUp() }
        report.tap()
        XCTAssertTrue(app.staticTexts["Ostatnie 7 dni"].waitForExistence(timeout: 5))
        sleep(1)
        shot("63-report")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Preferencje asystenta"].tap()
        XCTAssertTrue(app.switches["Wskazówka na ekranie Start"].waitForExistence(timeout: 5))
        shot("64-preferences")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()

        reach(app.buttons["Mapa mięśni"].firstMatch, app)
        app.buttons["Mapa mięśni"].firstMatch.tap()
        app.buttons["Dni od pracy"].tap()
        XCTAssertTrue(app.staticTexts["Dni od ostatniej pracy"].waitForExistence(timeout: 5))
        sleep(1)
        shot("65-map-days")
        app.buttons["4 tygodnie"].tap()
        sleep(1)
        shot("66-map-four-weeks")
        app.navigationBars.buttons.firstMatch.tap()

        // A past workout that is given up leaves nothing behind.
        app.buttons["Dodaj miniony trening"].tap()
        XCTAssertTrue(app.buttons["Anuluj"].waitForExistence(timeout: 5))
        sleep(1)
        shot("68-past-workout")
        app.buttons["Anuluj"].tap()
        reach(app.buttons["Rozpocznij trening"], app)
        sleep(1)

        reach(app.buttons["Rozpocznij trening"], app)
        app.buttons["Rozpocznij trening"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        enter("Wyciskanie na maszynie", into: search, app)
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyciskanie na maszynie'")).firstMatch
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        app.buttons["addPicked"].tap()
        let weight = app.textFields["weight"].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        let before = weight.value as? String
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Więcej o'")).firstMatch.tap()
        sleep(1)
        XCTAssertNotEqual(before, weight.value as? String)
        shot("67-quick-bar")
    }

    /// The machine on the stage carries the weight of the set that comes next, and follows when it changes.
    func testMachineLoad() {
        let films = ProcessInfo.processInfo.environment["FILM"] != nil
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.buttons["startWorkout"].tap()
        // A busy Mac sometimes misses a tap while the workout is still opening.
        let search = app.searchFields.firstMatch
        for _ in 0..<3 {
            app.buttons["Dodaj ćwiczenie"].firstMatch.tap()
            if search.waitForExistence(timeout: 10) { break }
        }
        XCTAssertTrue(search.exists)
        enter("Wyciskanie na maszynie", into: search, app)
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyciskanie na maszynie'")).firstMatch
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        app.buttons["addPicked"].tap()
        for (n, kg) in ["20", "50", "80"].enumerated() {
            let weight = app.textFields["weight"].firstMatch, reps = app.textFields["reps"].firstMatch
            XCTAssertTrue(weight.waitForExistence(timeout: 10))
            for (field, text) in [(weight, kg), (reps, "12")] {
                // At its end, so that deleting empties it.
                field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
                if let old = field.value as? String, !old.isEmpty { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2)) }
                field.typeText(text)
            }
            app.buttons["Gotowe"].firstMatch.tap()
            let name = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Wyciskanie na maszynie'")).firstMatch
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            name.tap()
            let shown = app.descendants(matching: .any)["shownLoad"].firstMatch
            XCTAssertTrue(shown.waitForExistence(timeout: 20))
            XCTAssertTrue(shown.label.contains("\(kg) kg × 12"), "The stage shows the set of the workout, not \(shown.label)")
            sleep(films ? 9 : 2)
            shot("130-load-\(kg)")
            if n == 1 {
                let figure = app.descendants(matching: .any)["exerciseAnimation"].firstMatch
                figure.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).press(forDuration: 0.05, thenDragTo: figure.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)), withVelocity: 160, thenHoldForDuration: 0.1)
                sleep(films ? 9 : 1)
                shot("131-load-turned")
                app.buttons["Mięśnie"].firstMatch.tap()
                sleep(films ? 4 : 1)
                shot("132-load-muscles")
            }
            app.buttons["Zamknij"].firstMatch.tap()
        }
    }

    /// One exercise of each kind of equipment with its last weight. Only run by name, to look at the movements.
    func testKeyExercises() {
        let films = ProcessInfo.processInfo.environment["FILM"] != nil
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestHeavy")
        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["Ćwiczenia"].firstMatch, app)
        app.buttons["Ćwiczenia"].firstMatch.tap()
        for (n, name) in ["Przysiad ze sztangą", "Martwy ciąg", "Wyciskanie sztangi leżąc", "Wyciskanie hantli nad głowę", "Ściąganie drążka do klatki", "Wypychanie nogami na suwnicy", "Podciąganie nachwytem"].enumerated() {
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10))
            if let old = search.value as? String, n > 0 {
                // At its end, so that deleting empties it.
                search.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
                search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
                search.typeText(name)
            } else { enter(name, into: search, app) }
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            row.tap()
            XCTAssertTrue(app.descendants(matching: .any)["exerciseAnimation"].firstMatch.waitForExistence(timeout: 20))
            sleep(films ? 9 : 2)
            shot("14\(n)-key-exercise")
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    /// The figure moves on the exercise page, stops when asked and turns when dragged.
    func testExerciseAnimation() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["Ćwiczenia"].firstMatch, app)
        app.buttons["Ćwiczenia"].firstMatch.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        enter("Przysiad ze sztangą", into: search, app)
        let squat = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Przysiad ze sztangą'")).firstMatch
        XCTAssertTrue(squat.waitForExistence(timeout: 5))
        squat.tap()
        let figure = app.descendants(matching: .any)["exerciseAnimation"].firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout: 20))
        sleep(1)
        shot("22-animation")
        let first = figure.screenshot().pngRepresentation
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertNotEqual(first, figure.screenshot().pngRepresentation, "The figure must move")
        app.buttons["animationPlayPause"].tap()
        XCTAssertTrue(app.buttons["Odtwórz animację"].waitForExistence(timeout: 3))
        sleep(1)
        let still = figure.screenshot().pngRepresentation
        sleep(1)
        XCTAssertEqual(still, figure.screenshot().pngRepresentation, "A stopped figure must stay still")
        figure.swipeLeft()
        sleep(1)
        XCTAssertNotEqual(still, figure.screenshot().pngRepresentation, "Dragging must turn the figure")
        shot("23-animation-turned")
    }

    /// Search online, scan by typing a code, add an unknown product, and find it again without the internet.
    func testFoodLookup() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestFood")
        app.tabBars.buttons["Dieta"].tap()
        app.buttons["Dodaj jedzenie"].firstMatch.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        enter("skyr wan", into: search, app)
        app.buttons["searchOnline"].tap()
        let found = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Skyr waniliowy'")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        shot("50-food-online")
        found.tap()
        XCTAssertTrue(app.buttons["logProduct"].waitForExistence(timeout: 5))
        sleep(1)
        shot("51-food-amount")
        app.buttons["logProduct"].tap()
        XCTAssertTrue(app.staticTexts["Skyr waniliowy"].waitForExistence(timeout: 5))
        shot("52-food-day")

        openScanner(app, code: "5900000000039")
        XCTAssertTrue(app.buttons["Dodaj ten produkt"].waitForExistence(timeout: 5))
        shot("53-food-not-found")
        app.buttons["Dodaj ten produkt"].tap()
        let name = app.textFields["Nazwa"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Domowy hummus")
        app.textFields["Kalorie"].tap()
        app.textFields["Kalorie"].typeText("250")
        app.buttons["Zapisz"].tap()
        XCTAssertTrue(app.buttons["logProduct"].waitForExistence(timeout: 5))
        app.buttons["logProduct"].tap()
        XCTAssertTrue(app.staticTexts["Domowy hummus"].waitForExistence(timeout: 5))

        openScanner(app, code: "5900000000039")
        XCTAssertTrue(app.staticTexts["Domowy hummus"].waitForExistence(timeout: 5), "A saved product must be found by its code")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Zamknij"].tap()

        openScanner(app, code: "5900000000022")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'brakuje: białko'")).firstMatch.waitForExistence(timeout: 5))
        shot("54-food-review")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Zamknij"].tap()

        app.swipeUp()
        app.buttons["Historia i wykresy"].tap()
        XCTAssertTrue(app.staticTexts["Średnio dziennie"].waitForExistence(timeout: 5))
        sleep(1)
        shot("55-food-history")
        app.swipeUp()
        app.swipeUp()
        sleep(1)
        shot("56-food-history-macros")
    }

    private func openScanner(_ app: XCUIApplication, code: String) {
        app.buttons["Dodaj jedzenie"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Skanuj kod kreskowy"].waitForExistence(timeout: 5))
        app.buttons["Skanuj kod kreskowy"].tap()
        let field = app.textFields["typedCode"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(code)
        app.buttons["Szukaj"].firstMatch.tap()
    }

    /// English machine names find the Polish exercise, and an unknown machine gets suggested muscles.
    func testExerciseNames() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["Ćwiczenia"], app)
        app.buttons["Ćwiczenia"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        enter("chest press", into: search, app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wyciskanie na maszynie'")).firstMatch.waitForExistence(timeout: 5))
        shot("60-exercise-english")
        search.buttons.firstMatch.tap()
        search.typeText("Leg Press Technogym")
        XCTAssertTrue(app.buttons["createFromSearch"].waitForExistence(timeout: 5))
        app.buttons["createFromSearch"].tap()
        XCTAssertTrue(app.buttons["useSuggestion"].waitForExistence(timeout: 5))
        app.buttons["useSuggestion"].tap()
        sleep(1)
        shot("61-exercise-suggestion")
        app.buttons["Zapisz"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Leg Press Technogym'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// Targets for the next workout, volume analysis and private photos.
    func testAnalysisAndPhotos() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons.matching(NSPredicate(format: "label CONTAINS 'serii'")).firstMatch, app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'serii'")).firstMatch.tap()
        let advice = app.staticTexts["Zalecenia"]
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<4 where !advice.isHittable { app.swipeUp() }
        XCTAssertTrue(advice.isHittable)
        shot("70-advice-latest")

        app.tabBars.buttons["Postępy"].tap()
        app.staticTexts["Zdjęcia sylwetki"].firstMatch.tap()
        XCTAssertTrue(app.buttons["addPhoto"].waitForExistence(timeout: 5))
        sleep(1)
        shot("71-photos")
        app.buttons["Porównaj"].tap()
        XCTAssertTrue(app.staticTexts["Przed"].waitForExistence(timeout: 5))
        sleep(1)
        shot("72-photos-compare")
        app.buttons["Zamknij"].tap()
        app.buttons["addPhoto"].tap()
        XCTAssertTrue(app.buttons["Wybierz z galerii"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Zapisz"].isEnabled)
        app.buttons["Anuluj"].tap()
        app.navigationBars.buttons.firstMatch.tap()

        let composition = app.staticTexts["Skład ciała"]
        for _ in 0..<3 where !composition.isHittable { app.swipeUp() }
        sleep(1)
        shot("75-composition")
        for _ in 0..<3 where !app.buttons["page-Trening"].isHittable { app.swipeDown() }
        app.buttons["page-Trening"].tap()
        let statistics = app.buttons["Statystyki treningu"]
        for _ in 0..<4 where !statistics.isHittable { app.swipeUp() }
        statistics.tap()
        XCTAssertTrue(app.staticTexts["Zmiana siły"].waitForExistence(timeout: 5))
        shot("76-statistics")
        app.navigationBars.buttons.firstMatch.tap()
        let analysis = app.buttons["Analiza objętości i proporcji"]
        for _ in 0..<4 where !analysis.isHittable { app.swipeUp() }
        analysis.tap()
        XCTAssertTrue(app.staticTexts["Serie w tygodniu"].waitForExistence(timeout: 5))
        sleep(1)
        shot("73-volume")
        app.swipeUp()
        sleep(1)
        shot("74-volume-balance")
        app.navigationBars.buttons.firstMatch.tap()

        let map = app.buttons["Zobacz mapę mięśni"]
        for _ in 0..<4 where !map.isHittable { app.swipeUp() }
        map.tap()
        XCTAssertTrue(app.buttons["Poprzedni tydzień"].waitForExistence(timeout: 5))
        app.buttons["Poprzedni tydzień"].tap()
        app.buttons["openModel"].tap()
        let model = app.descendants(matching: .any)["muscleModel"]
        XCTAssertTrue(model.waitForExistence(timeout: 30))
        sleep(2)
        shot("77-model")
        app.buttons["Przód"].tap()
        sleep(1)
        // The middle of the chest, a little to the side of the breastbone.
        model.coordinate(withNormalizedOffset: CGVector(dx: 0.58, dy: 0.26)).tap()
        XCTAssertTrue(app.buttons["muscleInfo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["muscleInfo"].label.contains("Klatka piersiowa"), app.buttons["muscleInfo"].label)
        shot("78-model-front")
        app.buttons["Tył"].tap()
        sleep(1)
        shot("79-model-back")
        app.buttons["muscleInfo"].tap()
        XCTAssertTrue(app.staticTexts["W wybranym tygodniu"].waitForExistence(timeout: 5))
    }

    /// Adds the signed shortcut to the real Shortcuts app of the simulator and lets it read the simulator's Apple Health.
    /// Not in the usual parts, because those screens belong to iOS. Run it with [only testRealShortcut].
    func testRealShortcut() {
        // Fills Apple Health first.
        var app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestHealth")
        app.tabBars.buttons["Profil"].tap()
        app.staticTexts["Apple Zdrowie"].firstMatch.tap()
        app.buttons["connectHealth"].tap()
        allowHealth(app)
        XCTAssertTrue(app.staticTexts["Dni z aktywnością"].waitForExistence(timeout: 60))

        app = launch("-forgeTestReset", "-forgeTestSample")
        app.tabBars.buttons["Profil"].tap()
        app.staticTexts["Apple Zdrowie"].firstMatch.tap()
        let add = app.buttons["addShortcut"].firstMatch
        XCTAssertTrue(app.buttons["connectHealth"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !(add.exists && add.isHittable) { app.swipeUp() }
        add.tap()
        sleep(4)
        shot("160-share")
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts"), springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // The share sheet needs a while before it takes a tap.
        for n in 0..<9 where shortcuts.state != .runningForeground {
            sleep(3)
            // The sheet belongs to another process, and a tap on its element sometimes goes nowhere. Its place always works.
            let isOpen = [app, springboard].contains { $0.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Skróty', 'Shortcuts'}")).firstMatch.exists }
            shot("160-share-\(n)")
            if !isOpen {
                // On a slow Mac the first tap can get lost.
                if add.exists, add.isHittable { add.tap() }
                continue
            }
            if n % 2 == 0 {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.17, dy: 0.745)).tap()
                if shortcuts.wait(for: .runningForeground, timeout: 8) { break }
                continue
            }
            for place in [app, springboard] {
                let target = place.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Skróty', 'Shortcuts'}")).firstMatch
                // While Shortcuts opens, the home screen lists its window under the same name.
                if target.exists, target.isHittable, target.frame.height < 200 { target.tap(); break }
            }
            _ = shortcuts.wait(for: .runningForeground, timeout: 6)
        }
        XCTAssertEqual(shortcuts.state, .runningForeground)
        for n in 0..<4 {
            sleep(4)
            shot("161-import-\(n)")
            let confirm = shortcuts.buttons.matching(NSPredicate(format: "label IN {'Dodaj skrót', 'Add Shortcut', 'Continue', 'Dalej'}")).firstMatch
            // A second import asks first, above the same button.
            let replace = shortcuts.buttons.matching(NSPredicate(format: "label IN {'Replace', 'Zastąp'}")).firstMatch
            if replace.exists { replace.tap() } else if confirm.exists { confirm.tap() }
        }
        // The editor is open now. It offers access to each kind of data and shows what the filters understood.
        for n in 0..<26 {
            let allow = shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Allow Access', 'Pozwól na dostęp', 'Zezwól na dostęp'}")).firstMatch
            if allow.exists, allow.isHittable {
                allow.tap()
                sleep(3)
                shot("162-access-\(n)")
                for place in [shortcuts, springboard] {
                    let all = place.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'UIA.Health.AuthSheet.AllCategoryButton' OR label IN {'Turn On All', 'Włącz wszystkie', 'Włącz wszystko'}")).firstMatch
                    if all.exists { all.tap() }
                    let ok = place.buttons.matching(NSPredicate(format: "identifier == 'UIA.Health.Allow.Button' OR label IN {'Allow', 'Pozwól', 'Pozwalaj'}")).firstMatch
                    if ok.exists { ok.tap(); break }
                }
                sleep(1)
            } else {
                shortcuts.swipeUp(velocity: .slow)
            }
            shot("163-editor-\(n < 10 ? "0" : "")\(n)")
        }
        app.activate()
        let run = app.buttons["runShortcut"].firstMatch
        for _ in 0..<4 where !(run.exists && run.isHittable) { app.swipeUp() }
        run.tap()
        for n in 0..<14 {
            sleep(3)
            shot("17\(n < 10 ? "0" : "1")\(n % 10)-run")
            if app.staticTexts["Ostatnie pobranie"].exists { break }
            for place in [shortcuts, springboard] {
                let allow = place.buttons.matching(NSPredicate(format: "label IN {'Zawsze pozwalaj', 'Always Allow', 'Pozwalaj', 'Allow', 'Zezwól', 'Turn On All', 'Włącz wszystko', 'Open', 'Otwórz', 'OK'}")).firstMatch
                if allow.exists, allow.isHittable { allow.tap(); break }
            }
        }
        _ = app.wait(for: .runningForeground, timeout: 20)
        sleep(2)
        shot("180-real-back")
        // The row sits at the top of the page, and the button that was tapped is further down.
        for _ in 0..<4 where !app.staticTexts["Ostatnie pobranie"].exists { app.swipeDown() }
        shot("181-real-result")
        XCTAssertTrue(app.staticTexts["Ostatnie pobranie"].waitForExistence(timeout: 5))
    }

    /// The way around a signature without HealthKit. The Shortcuts app itself is replaced: the simulator may not have it.
    func testHealthShortcut() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestShortcut")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Profil"].tap()
        app.staticTexts["Apple Zdrowie"].firstMatch.tap()
        let run = app.buttons["runShortcut"].firstMatch
        XCTAssertTrue(app.buttons["connectHealth"].waitForExistence(timeout: 5))
        for _ in 0..<4 where !(run.exists && run.isHittable) { app.swipeUp() }
        XCTAssertTrue(app.buttons["addShortcut"].firstMatch.exists, "The shortcut must be inside the app")
        shot("150-shortcut-intro")
        run.tap()
        XCTAssertTrue(app.staticTexts["Dni z aktywnością"].waitForExistence(timeout: 10))
        shot("151-shortcut-connected")
        app.tabBars.buttons["Start"].tap()
        let card = app.staticTexts["kcal aktywne"]
        for _ in 0..<5 where !(card.exists && card.isHittable) { app.swipeUp() }
        XCTAssertTrue(card.exists)
        shot("152-shortcut-home")
    }

    /// The real HealthKit store of the simulator: permission, import, linking and charts.
    func testAppleHealth() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestHealth")
        XCTAssertTrue(app.staticTexts["Połącz Apple Zdrowie"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Profil"].tap()
        app.staticTexts["Apple Zdrowie"].firstMatch.tap()
        XCTAssertTrue(app.buttons["connectHealth"].waitForExistence(timeout: 5))
        shot("40-health-intro")
        app.buttons["connectHealth"].tap()

        allowHealth(app)
        XCTAssertTrue(app.staticTexts["Połączone z treningami FORGE"].waitForExistence(timeout: 60), "The import must finish")
        sleep(1)
        shot("42-health-connected")

        app.tabBars.buttons["Start"].tap()
        XCTAssertTrue(app.staticTexts["kcal aktywne"].waitForExistence(timeout: 10))
        shot("43-health-home")

        app.tabBars.buttons["Trening"].tap()
        let run = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bieg'"))
        reach(run.firstMatch, app)
        XCTAssertEqual(run.count, 1, "The second recording of the run must be hidden")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Trening siłowy'")).firstMatch.exists, "The strength recording belongs to a FORGE workout")
        shot("44-health-history")
        run.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["najwyższe"].waitForExistence(timeout: 10))
        sleep(1)
        shot("45-health-run")
        app.navigationBars.buttons.firstMatch.tap()

        reach(app.buttons.matching(NSPredicate(format: "label CONTAINS 'serii'")).firstMatch, app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'serii'")).firstMatch.tap()
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Tętno"].waitForExistence(timeout: 10))
        sleep(1)
        shot("46-health-session")

        app.tabBars.buttons["Postępy"].tap()
        app.buttons["page-Ruch"].tap()
        XCTAssertTrue(app.staticTexts["Kroki"].waitForExistence(timeout: 5))
        sleep(1)
        shot("47-health-activity")
        app.buttons["chartRange"].tap()
        app.buttons["30 dni"].tap()
        app.swipeUp()
        sleep(1)
        shot("48-health-activity-month")

        // No watch in the simulator, so the running workout must say that nothing was found.
        app.tabBars.buttons["Start"].tap()
        app.buttons["startWorkout"].tap()
        XCTAssertTrue(app.staticTexts["Nie wykryto aktywnego treningu Apple"].waitForExistence(timeout: 10))
        shot("49-apple-workout-card")
    }

    /// The lock with a stand-in for Face ID that refuses the first try, also above the running workout.
    func testAppLock() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestLock")
        app.tabBars.buttons["Profil"].tap()
        let row = app.staticTexts["Blokada i podgląd"].firstMatch
        XCTAssertTrue(app.staticTexts["Mapa mięśni"].firstMatch.waitForExistence(timeout: 20))
        // The list makes its lower rows only once they come near the screen.
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        let toggle = app.switches["locksApp"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.switches.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Pytaj ponownie"].firstMatch.waitForExistence(timeout: 5), "The lock must be on")
        shot("95-lock-settings")
        app.tabBars.buttons["Start"].tap()
        app.buttons["startWorkout"].tap()
        XCTAssertTrue(app.buttons["Dodaj ćwiczenie"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        let unlock = app.buttons["unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 10), app.debugDescription)
        sleep(1)
        shot("96-locked")
        XCTAssertFalse(app.buttons["Dodaj ćwiczenie"].isHittable, "The workout must be covered")
        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Dodaj ćwiczenie"].isHittable, "The workout must still be there")
    }

    /// Undoing a deleted set, the step of a machine, long sets on the chart, and the question about sets without a tick.
    func testWorkoutSafety() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.buttons["startWorkout"].tap()
        app.buttons["Dodaj ćwiczenie"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        enter("Wyciskanie na maszynie", into: search, app)
        let press = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyciskanie na maszynie'")).firstMatch
        XCTAssertTrue(press.waitForExistence(timeout: 5))
        press.tap()
        app.buttons["addPicked"].tap()
        let reps = app.textFields["reps"], sets = app.buttons.matching(identifier: "complete")
        XCTAssertTrue(reps.firstMatch.waitForExistence(timeout: 5))
        enter("15", into: reps.firstMatch, app)
        app.buttons["Gotowe"].firstMatch.tap()
        // A tap opens another set.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Seria 2: '")).firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Seria 1: '")).firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        enter("14", into: reps.firstMatch, app)
        app.buttons["Gotowe"].firstMatch.tap()

        app.buttons["Seria 1, opcje"].tap()
        app.buttons["Usuń serię"].tap()
        let undo = app.buttons["undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertEqual(sets.count, 2)
        shot("90-undo-set")
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        sleep(1)
        XCTAssertEqual(sets.count, 3)
        XCTAssertEqual(reps.firstMatch.value as? String, "15", "The same set must come back to the same place")

        app.buttons["Opcje ćwiczenia Wyciskanie na maszynie"].tap()
        app.buttons["Skok ciężaru…"].tap()
        let ten = app.buttons["10 kg"]
        XCTAssertTrue(ten.waitForExistence(timeout: 5), app.debugDescription)
        shot("91-step")
        ten.tap()
        XCTAssertTrue(app.buttons["Więcej o 10 kg"].waitForExistence(timeout: 5), "The quick buttons must use the step of the machine")

        app.staticTexts["Wyciskanie na maszynie"].firstMatch.tap()
        let metric = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Szacowany 1RM'")).firstMatch
        XCTAssertTrue(metric.waitForExistence(timeout: 5), app.debugDescription)
        for _ in 0..<5 where !metric.isHittable { app.swipeUp() }
        metric.tap()
        app.buttons["Powtórzenia przy ciężarze"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["lastComparison"].waitForExistence(timeout: 5))
        sleep(1)
        shot("92-reps-at-weight")
        app.buttons["Zamknij"].tap()

        app.buttons["complete"].firstMatch.tap()
        app.buttons["Zakończ"].tap()
        let keep = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Zakończ i zachowaj'")).firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        shot("93-unticked")
        XCTAssertTrue(app.buttons["Wróć do treningu"].firstMatch.isHittable, "Going back must be a visible choice")
        app.buttons["Usuń nieukończone i zakończ"].firstMatch.tap()
        XCTAssertTrue(app.alerts.buttons["Usuń i zakończ"].waitForExistence(timeout: 5), "Deleting must be confirmed")
        shot("94-confirm")
        app.alerts.buttons["Wróć do treningu"].tap()
        app.buttons["Zakończ"].tap()
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        keep.tap()
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 5))
    }

    /// A password typed twice, encryption, and the system's save dialog.
    func testBackup() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        app.tabBars.buttons["Profil"].tap()
        let row = app.staticTexts["Eksport i kopia danych"].firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.buttons["createBackup"].waitForExistence(timeout: 5))
        shot("24-data")
        app.buttons["createBackup"].tap()
        let encrypt = app.buttons["encryptBackup"]
        XCTAssertTrue(encrypt.waitForExistence(timeout: 5))
        app.switches["Pokaż hasło"].switches.firstMatch.tap()
        let first = app.textFields["backupPassword"], second = app.textFields["backupPasswordAgain"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        first.typeText("tajne haslo 1")
        second.tap()
        second.typeText("tajne haslo 2")
        XCTAssertFalse(encrypt.isEnabled, "Two different passwords must not be accepted")
        shot("25-backup-mismatch")
        second.typeText(XCUIKeyboardKey.delete.rawValue + "1")
        XCTAssertTrue(encrypt.isEnabled)
        encrypt.tap()
        let ready = app.staticTexts["Kopia jest gotowa, ale jeszcze nie jest zapisana."]
        XCTAssertTrue(ready.waitForExistence(timeout: 60), app.debugDescription)
        sleep(3)
        shot("26-backup-save")

        // Save it in Files, then restore it from there.
        let save = app.buttons.matching(NSPredicate(format: "label IN {'Zachowaj', 'Save'}")).firstMatch
        // iOS draws this sheet itself, and on a busy Mac it stays empty for a while.
        XCTAssertTrue(save.waitForExistence(timeout: 60), app.debugDescription)
        save.tap()
        let replace = app.buttons.matching(NSPredicate(format: "label IN {'Zastąp', 'Replace'}")).firstMatch
        if replace.waitForExistence(timeout: 2) { replace.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["backupSaved"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        shot("27-backup-saved")
        app.buttons["Gotowe"].firstMatch.tap()

        app.buttons["restoreBackup"].tap()
        // iOS opens the picker where it was last: recent files, the list of places, or a folder.
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "elementType == %d AND (label BEGINSWITH 'FORGE 20' OR identifier BEGINSWITH 'FORGE 20')", XCUIElement.ElementType.cell.rawValue)).firstMatch
        if !file.waitForExistence(timeout: 5) {
            app.buttons["Przeglądaj"].firstMatch.tap()
            let place = app.cells.matching(NSPredicate(format: "label CONTAINS 'iPhonie' OR identifier CONTAINS 'iPhonie' OR label CONTAINS 'On My iPhone' OR identifier CONTAINS 'LocalStorage'")).firstMatch
            let placeText = app.staticTexts.matching(NSPredicate(format: "label IN {'Na moim iPhonie', 'Na moim iPhone', 'On My iPhone'}")).firstMatch
            if !file.waitForExistence(timeout: 3) {
                sleep(1)
                shot("26b-picker")
                if place.exists { place.tap() } else if placeText.exists { placeText.tap() }
            }
        }
        XCTAssertTrue(file.waitForExistence(timeout: 10), app.debugDescription)
        file.tap()
        let password = app.secureTextFields["restorePassword"], open = app.buttons["openBackup"]
        // The picker belongs to iOS, and on a slow Mac it misses a tap while it still slides in.
        if !password.waitForExistence(timeout: 10), file.exists, file.isHittable { file.tap() }
        XCTAssertTrue(password.waitForExistence(timeout: 10), app.debugDescription)
        password.tap()
        password.typeText("zle haslo")
        open.tap()
        XCTAssertTrue(app.descendants(matching: .any)["restoreError"].firstMatch.waitForExistence(timeout: 30), "A wrong password must be refused")
        shot("28-restore-refused")
        password.tap()
        password.typeText("tajne haslo 1")
        open.tap()
        let restore = app.buttons["restoreNow"]
        XCTAssertTrue(restore.waitForExistence(timeout: 30), app.debugDescription)
        shot("29-restore-review")
        restore.tap()
        let done = app.descendants(matching: .any)["restoreDone"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Wszystko z tej kopii już tu było'")).firstMatch.exists, app.debugDescription)
        shot("33-restore-done")
    }

    /// The permission sheet belongs to iOS, and its language and identifiers depend on the version.
    private func allowHealth(_ app: XCUIApplication) {
        let all = app.descendants(matching: .any).matching(NSPredicate(format:
            "identifier == 'UIA.Health.AuthSheet.AllCategoryButton' OR label IN {'Turn On All', 'Włącz wszystkie', 'Włącz wszystko'}")).firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 60), "The permission sheet must appear: \(app.debugDescription)")
        shot("41-health-permission")
        all.tap()
        let allow = app.buttons.matching(NSPredicate(format: "identifier == 'UIA.Health.Allow.Button' OR label IN {'Allow', 'Pozwól', 'Pozwalaj'}")).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 5), app.debugDescription)
        allow.tap()
    }

    /// What everybody meets every day: the choice of a workout, one line of advice, food sets, the month and the lighter week.
    func testEveryday() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestLighter")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        sleep(2)
        shot("170-home")
        let tip = app.buttons["weeklyTip"]
        if tip.waitForExistence(timeout: 5) {
            tip.tap()
            sleep(1)
            shot("171-home-tip")
        }

        // Without a plan there is one offer and the way to ready plans. With it, every day can be chosen.
        app.tabBars.buttons["Trening"].tap()
        sleep(2)
        shot("172-training-no-plan")
        reach(app.buttons["moreWorkouts"], app)
        app.buttons["moreWorkouts"].tap()
        app.buttons["readyPlan"].firstMatch.tap()
        let add = app.buttons["addReadyPlan"]
        reach(add, app)
        add.tap()
        for _ in 0..<2 { app.swipeDown() }
        let choices = app.buttons.matching(identifier: "workoutChoice")
        XCTAssertTrue(choices.element(boundBy: 2).waitForExistence(timeout: 5), "Two days and the gaps")
        sleep(1)
        shot("173-training-choice")
        let other = choices.element(boundBy: 1), name = other.label
        other.tap()
        sleep(1)
        shot("174-training-other")
        XCTAssertEqual(app.buttons["startPlanDay"].label, "Zacznij: \(name)")
        app.buttons["startPlanDay"].tap()
        XCTAssertTrue(app.textFields["reps"].firstMatch.waitForExistence(timeout: 10))
        // The plan says 3 sets, a lighter week makes 2 of them.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Plan: 2 ×'")).firstMatch.exists)
        shot("175-lighter-workout")
        app.buttons["Zwiń trening"].tap()

        app.tabBars.buttons["Postępy"].tap()
        sleep(2)
        shot("176-progress")
        app.buttons["monthSummary"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["improvement"].waitForExistence(timeout: 10))
        sleep(1)
        shot("177-month")
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["Dieta"].tap()
        sleep(1)
        shot("178-diet")
        let save = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'jako zestaw'")).firstMatch
        reach(save, app)
        save.tap()
        XCTAssertTrue(app.alerts.buttons["Zapisz"].waitForExistence(timeout: 5))
        shot("179-food-set-name")
        app.alerts.buttons["Zapisz"].tap()
        let set = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Dodaj zestaw'")).firstMatch
        reach(set, app)
        set.tap()
        XCTAssertTrue(app.buttons["undo"].waitForExistence(timeout: 5))
        sleep(1)
        shot("180-food-set-added")
        app.buttons["undo"].tap()
    }

    /// 0.11: a shorter workout, a muscle that rests, what the week did, two periods side by side.
    func testSmartTraining() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["moreWorkouts"], app)
        app.buttons["moreWorkouts"].tap()
        app.buttons["readyPlan"].firstMatch.tap()
        reach(app.buttons["addReadyPlan"], app)
        app.buttons["addReadyPlan"].tap()
        for _ in 0..<2 { app.swipeDown() }

        // Less time.
        XCTAssertTrue(app.buttons["shortWorkout"].waitForExistence(timeout: 5))
        sleep(1)
        shot("200-plan-card")
        app.buttons["shortWorkout"].tap()
        XCTAssertTrue(app.buttons["minutes-30"].waitForExistence(timeout: 5))
        sleep(1)
        shot("201-short-45")
        app.buttons["minutes-30"].tap()
        sleep(1)
        shot("202-short-30")
        XCTAssertTrue(app.buttons["bringBack"].firstMatch.exists, "Half an hour can't hold a whole day")
        app.swipeUp()
        sleep(1)
        shot("203-short-30-lower")
        app.buttons["Anuluj"].tap()

        // A muscle that hurts.
        XCTAssertTrue(app.buttons["avoidMuscle"].waitForExistence(timeout: 5))
        app.buttons["avoidMuscle"].tap()
        XCTAssertTrue(app.buttons["muscleList"].waitForExistence(timeout: 5))
        sleep(1)
        shot("204-avoid")
        app.buttons["muscleList"].tap()
        app.buttons["Przedni bark"].tap()
        let start = app.buttons["startAdapted"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        for _ in 0..<2 { app.swipeUp() }
        sleep(1)
        shot("205-avoid-proposal")
        XCTAssertTrue(app.buttons["decision"].firstMatch.exists)
        app.buttons["level-limit"].tap()
        sleep(1)
        shot("206-avoid-limit")
        start.tap()
        XCTAssertTrue(app.textFields["reps"].firstMatch.waitForExistence(timeout: 10), "The adapted workout must open")
        sleep(1)
        shot("207-adapted-workout")
        app.buttons["complete"].firstMatch.tap()
        app.buttons["Zakończ"].tap()
// Sets that were filled in but not ticked are never saved as done without asking.
        if app.buttons["Usuń nieukończone i zakończ"].waitForExistence(timeout: 3) {
            app.buttons["Usuń nieukończone i zakończ"].tap()
            app.buttons["Usuń i zakończ"].firstMatch.tap()
        } else { app.buttons["Zakończ i zapisz"].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["Trening zapisany"].waitForExistence(timeout: 8))
        let adjustment = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Oszczędzane:'")).firstMatch
        reach(adjustment, app)
        sleep(1)
        shot("208-adjustment")
        app.buttons["Gotowe"].firstMatch.tap()

        // The week and two periods.
        reach(app.buttons["Mapa mięśni"].firstMatch, app)
        app.buttons["Mapa mięśni"].firstMatch.tap()
        app.buttons["Poprzedni tydzień"].tap()
        sleep(1)
        shot("210-week")
        reach(app.staticTexts["weekReading"], app)
        sleep(1)
        shot("211-week-reading")
        app.swipeUp()
        sleep(1)
        shot("212-week-rows")
        let compare = app.buttons["Porównaj"]
        for _ in 0..<5 where !compare.isHittable { app.swipeDown() }
        compare.tap()
        for _ in 0..<3 { app.swipeDown() }
        XCTAssertTrue(app.buttons["periodNew"].waitForExistence(timeout: 5))
        app.buttons["periodNew"].tap()
        app.buttons["Ostatnie 4 tygodnie"].tap()
        sleep(1)
        shot("213-compare")
        for _ in 0..<2 { app.swipeUp() }
        sleep(1)
        shot("214-compare-list")
    }

    /// 0.11: three screenshots at once, two of them the same run, the questions of the assistant and the verdict of an exercise.
    func testImportAndProgress() {
        let app = launch("-forgeTestReset", "-forgeTestSample", "-forgeTestScreenshots")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        app.buttons["Dodaj ze zrzutu ekranu"].firstMatch.tap()
        let save = app.buttons["addCardio"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertEqual(save.label, "Dodaj 3")
        XCTAssertFalse(save.isEnabled, "A repeated run and an unsure ride need an answer first")
        sleep(1)
        shot("220-import")
        let join = app.buttons["joinDrafts"]
        reach(join, app)
        // A tap on a list that still glides only stops it.
        sleep(1)
        shot("221-import-twin")
        join.tap()
        XCTAssertTrue(app.buttons["confirmJoin"].waitForExistence(timeout: 5))
        sleep(1)
        shot("222-join")
        app.buttons["confirmJoin"].tap()
        XCTAssertTrue(app.buttons["confirmJoin"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(save.label, "Dodaj 2")
        let confirm = app.switches["confirmDraft"].firstMatch
        reach(confirm, app)
        sleep(1)
        shot("223-unsure")
        confirm.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(save.isEnabled, "Everything is answered")
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Trening"].tap()
        reach(app.buttons["Zapytaj asystenta"], app)
        app.buttons["Zapytaj asystenta"].tap()
        for (n, id) in ["weekLeast", "wasEnough", "nextWeek", "partProgress", "modifyToday", "shorten", "stagnation"].enumerated() {
            let question = app.buttons["ask-\(id)"]
            for _ in 0..<8 where !question.isHittable { app.swipeUp() }
            question.tap()
            XCTAssertTrue(app.staticTexts["answerSummary"].waitForExistence(timeout: 10), id)
            sleep(1)
            shot("23\(n)-answer-\(id)")
        }
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["Postępy"].tap()
        app.buttons["page-Siła"].tap()
        let verdict = app.descendants(matching: .any)["progressVerdict"].firstMatch
        reach(verdict, app)
        sleep(1)
        shot("240-verdict")
    }

    /// Puts the widget on the home screen of the simulator. Only run when asked for, because it depends on iOS itself.
    func testWidget() {
        let app = launch("-forgeTestReset", "-forgeTestSample")
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 20))
        sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(2)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2)
        sleep(1)
        shot("190-edit")
        for label in ["Edytuj", "Edit"] where board.buttons[label].exists { board.buttons[label].tap(); break }
        sleep(1)
        for label in ["Dodaj widżet", "Add Widget"] where board.buttons[label].exists { board.buttons[label].tap(); break }
        sleep(2)
        shot("191-gallery")
        let search = board.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("FORGE")
        sleep(2)
        shot("192-search")
        let found = board.cells.matching(NSPredicate(format: "label CONTAINS 'FORGE'")).firstMatch
        (found.exists ? found : board.staticTexts["FORGE"].firstMatch).tap()
        sleep(3)
        shot("193-small")
        board.swipeLeft()
        sleep(2)
        shot("194-medium")
        let add = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Dodaj widżet' OR label CONTAINS 'Add Widget'")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(6)
        shot("195-on-home")
    }
}
