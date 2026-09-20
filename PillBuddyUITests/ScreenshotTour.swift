import XCTest

/// Walks every screen and state of Pip, saving PNGs for the design gauntlet.
final class ScreenshotTour: XCTestCase {

    static let shotDir: URL = {
        let path = ProcessInfo.processInfo.environment["SHOT_DIR"] ?? "/Users/blakeyoung/Desktop/Coding/Accutane/Screenshots/latest"
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    override func setUpWithError() throws { continueAfterFailure = true }

    // MARK: Helpers

    @discardableResult
    private func launch(screen: String? = nil, seed: String) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-seed", seed]
        if let screen { args += ["-screen", screen] }
        app.launchArguments = args
        app.launch()
        Thread.sleep(forTimeInterval: 0.9)
        return app
    }

    private func shoot(_ name: String, after delay: TimeInterval = 0) {
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        let shot = XCUIScreen.main.screenshot()
        let url = Self.shotDir.appendingPathComponent("\(name).png")
        do { try shot.pngRepresentation.write(to: url) } catch {
            let a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
        }
    }

    private func burst(_ name: String, frames: Int, interval: TimeInterval) {
        for i in 0..<frames { shoot(String(format: "%@-f%02d", name, i), after: interval) }
    }

    private func scroll(_ app: XCUIApplication, up: Bool = true) {
        // Start above any pinned button bar so the drag lands on scrollable content.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.70 : 0.26))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.26 : 0.70))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: XCUIGestureVelocity.slow, thenHoldForDuration: 0.2)
        Thread.sleep(forTimeInterval: 0.5)
    }

    private func scrollTour(_ app: XCUIApplication, _ name: String, pages: Int) {
        shoot("\(name)-p0")
        for i in 1...pages { scroll(app); shoot("\(name)-p\(i)") }
    }

    private func tap(_ app: XCUIApplication, _ id: String, timeout: TimeInterval = 5) {
        let el = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(el.waitForExistence(timeout: timeout), "Missing element: \(id)")
        var tries = 0
        while !el.isHittable && tries < 6 { scroll(app); tries += 1 }
        el.tap()
    }

    /// Tap Next and make sure the flow actually moved on: a tap synthesised while a sheet is still tearing down can be swallowed, so retry once.
    private func advance(_ app: XCUIApplication, expecting id: String) {
        tap(app, "onboardingNext")
        let target = app.descendants(matching: .any)[id].firstMatch
        // The accessibility tree can lag behind the screen during the page slide. Wait; never tap again,
        // because a second tap can skip a page.
        XCTAssertTrue(target.waitForExistence(timeout: 20), "Next did not reach \(id)")
    }

    /// If setup is asking "Already took today's dose?", answer yes (scrolling back up to reach it), and capture it.
    private func answerTookToday(_ app: XCUIApplication, shot: String) {
        let yes = app.descendants(matching: .any)["tookToday-yes"].firstMatch
        guard yes.waitForExistence(timeout: 1.5) else { return }
        var tries = 0
        while !yes.isHittable && tries < 4 { scroll(app, up: false); tries += 1 }
        if yes.isHittable { yes.tap(); shoot(shot, after: 0.4) }
    }

    private func tapButton(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 5) {
        let b = app.buttons[label]
        XCTAssertTrue(b.waitForExistence(timeout: timeout), "Missing button: \(label)")
        b.tap()
    }

    private func dismissSystemAlert(_ name: String, prefer: [String] = ["Allow", "OK", "Allow While Using App"]) {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in prefer {
            let b = sb.buttons[label]
            if b.waitForExistence(timeout: 4) { shoot(name); b.tap(); return }
        }
    }

    // MARK: Tours

    func test01_Onboarding() {
        let app = launch(screen: "welcome", seed: "fresh")
        burst("01-welcome", frames: 3, interval: 0.5)
        advance(app, expecting: "birthYear")
        shoot("02-profile", after: 0.6)
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 8), "birth year wheel missing")
        wheel.adjust(toPickerWheelValue: "2003")
        shoot("02-profile-year", after: 0.5)
        tap(app, "sex-female")
        shoot("02-profile-filled", after: 0.4)
        scroll(app); shoot("02-profile-p1")
        advance(app, expecting: "onboardingAddMed")
        shoot("03-meds-empty", after: 0.6)
        tap(app, "onboardingAddMed")
        shoot("04-add-sheet", after: 0.8)
        let search = app.textFields["medSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.tap(); search.typeText("spr")
        shoot("04-add-search", after: 0.6)
        tap(app, "result-combined_oral_contraceptive")
        shoot("05-setup-p0", after: 0.9)
        scroll(app); shoot("05-setup-p1")
        scroll(app); shoot("05-setup-p2")
        scroll(app); shoot("05-setup-p3")
        answerTookToday(app, shot: "05-setup-took-today")
        tap(app, "saveMedication")
        shoot("03-meds-one", after: 0.9)
        tap(app, "onboardingAddMed")
        let s2 = app.textFields["medSearch"]; XCTAssertTrue(s2.waitForExistence(timeout: 4)); s2.tap(); s2.typeText("accut")
        tap(app, "result-isotretinoin")
        shoot("05-setup-iso-p0", after: 0.9)
        scroll(app); shoot("05-setup-iso-p1")
        scroll(app); shoot("05-setup-iso-p2")
        answerTookToday(app, shot: "05-setup-iso-took-today")
        tap(app, "saveMedication")
        shoot("03-meds-two", after: 0.9)
        advance(app, expecting: "reminder-bannerOnly")
        burst("06-reminders", frames: 4, interval: 0.6)
        tap(app, "reminder-bannerOnly")
        shoot("06-reminders-picked", after: 0.3)
        advance(app, expecting: "consentShare")
        shoot("07-consent", after: 0.6)
        // The consent page fits on screen; tap straight away.
        tap(app, "consentShare")
        shoot("08-done", after: 0.7)
        tap(app, "onboardingNext")
        dismissSystemAlert("09-permission")
        shoot("10-today-after-onboarding", after: 1.2)
    }

    func test02_TodayStates() {
        for seed in ["typical", "accutane", "missed", "allmeds", "streak", "fresh"] {
            let app = launch(screen: "today", seed: seed)
            scrollTour(app, "20-today-\(seed)", pages: seed == "allmeds" ? 2 : 1)
        }
    }

    func test03_LogDose() {
        let app = launch(screen: "today", seed: "typical")
        shoot("30-log-00-before")
        // 1. log a miss on the overdue OC row
        let miss = app.descendants(matching: .any)["dose-miss-combined_oral_contraceptive"].firstMatch
        XCTAssertTrue(miss.waitForExistence(timeout: 4), "Missed it? button missing")
        miss.tap()
        shoot("32-miss-sheet", after: 1.0)
        tap(app, "reason-forgot")
        shoot("33-after-missed", after: 0.9)
        XCTAssertTrue(app.descendants(matching: .any)["dose-advice-combined_oral_contraceptive"].firstMatch.waitForExistence(timeout: 3), "No what-to-do line after a logged miss")
        // 2. take it anyway (late)
        tap(app, "dose-take-combined_oral_contraceptive")
        burst("30-log-take", frames: 8, interval: 0.22)
        shoot("30-log-99-settled", after: 1.2)
        // 3. undo via the visible Undo under the check
        let undo = app.descendants(matching: .any)["dose-undo-combined_oral_contraceptive"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 4), "Undo missing")
        shoot("34-before-undo")
        undo.tap()
        shoot("35-after-undo", after: 0.7)
    }

    func test04_MedsListAndDetail() {
        let app = launch(screen: "meds", seed: "allmeds")
        scrollTour(app, "40-meds-list", pages: 2)
        tap(app, "medcard-atorvastatin")
        burst("41-detail-atorvastatin-hero", frames: 8, interval: 0.6)
        scroll(app); shoot("41-detail-atorvastatin-p1")
        scroll(app); shoot("41-detail-atorvastatin-p2")
        for title in ["How to take it", "Missed a dose?", "Never do this", "What to expect", "Worth knowing"] {
            let b = app.descendants(matching: .any)["section-\(title)"]
            if !b.exists || !b.isHittable { scroll(app) }
            if b.waitForExistence(timeout: 3) { b.tap(); shoot("42-section-\(title.prefix(10).replacingOccurrences(of: " ", with: "_"))", after: 0.6); scroll(app) }
        }
        shoot("43-quiz-p0")
        let opt = app.descendants(matching: .any)["quiz-option-0"]
        if !opt.exists || !opt.isHittable { scroll(app) }
        if opt.waitForExistence(timeout: 3) {
            opt.tap(); shoot("43-quiz-answered", after: 0.6)
            let next = app.descendants(matching: .any)["quiz-next"]
            if next.waitForExistence(timeout: 3) { next.tap(); shoot("43-quiz-q2", after: 0.5) }
        }
        scroll(app); shoot("44-schedule")
    }

    func test05_FeaturedHeroes() {
        for id in ["combined_oral_contraceptive", "isotretinoin", "lisinopril", "metformin"] {
            let app = launch(screen: "med:\(id)", seed: "allmeds")
            burst("45-hero-\(id)", frames: id == "combined_oral_contraceptive" ? 13 : 9, interval: 0.6)
            scroll(app); shoot("45-hero-\(id)-p1")
            _ = app
        }
        let pop = launch(screen: "med:progestin_only_pill", seed: "pop")
        burst("46-hero-progestin_only_pill", frames: 13, interval: 0.6)
        scroll(pop); shoot("46-pop-p1")
        scroll(pop); shoot("46-pop-p2")
        // Slynd: the one mini pill with a 24 + 4 pack and a 24-hour window. Brand gates the grid.
        let slynd = launch(screen: "med:progestin_only_pill", seed: "slynd")
        shoot("46-slynd-p0", after: 0.6)
        scroll(slynd); shoot("46-slynd-p1")
        // Yaz: 24 + 4 combination pill, recognised from the brand.
        let yaz = launch(screen: "med:combined_oral_contraceptive", seed: "allmeds")
        scroll(yaz); shoot("47-yaz-24-4-p1")
    }

    func test06_PackAndGraduate() {
        let app = launch(screen: "med:combined_oral_contraceptive", seed: "streak")
        scroll(app); shoot("50-pack-p1")
        scroll(app); shoot("50-pack-p2")
        // take today's (last placebo) pill from the Today card at the top, then graduate
        let took = app.buttons["Took it"].firstMatch
        if took.waitForExistence(timeout: 3) {
            var tries = 0
            while !took.isHittable && tries < 8 { scroll(app, up: false); tries += 1 }
            took.tap(); shoot("51-pack-last-taken", after: 0.7)
        }
        scroll(app)
        let grad = app.descendants(matching: .any)["graduatePack"].firstMatch
        XCTAssertTrue(grad.waitForExistence(timeout: 4), "Graduate button missing after last pill")
        shoot("52-graduate-ready")
        grad.tap()
        burst("53-graduated", frames: 6, interval: 0.3)
        let callout = app.descendants(matching: .any)["graduatedCallout"].firstMatch
        XCTAssertTrue(callout.waitForExistence(timeout: 3))
        XCTAssertTrue(callout.isHittable, "Graduation callout should be scrolled into view")
        let missedApp = launch(screen: "med:combined_oral_contraceptive", seed: "missed")
        shoot("54-pack-missed-p0", after: 0.5)
        XCTAssertTrue(missedApp.descendants(matching: .any)["missedRunCallout"].firstMatch.waitForExistence(timeout: 3), "Missed-run plan missing on Today card")
        scroll(missedApp); shoot("54-pack-missed-p1"); scroll(missedApp); shoot("54-pack-missed-p2")
    }

    func test07_AddAndVoice() {
        let app = launch(screen: "meds", seed: "fresh")
        shoot("60-meds-empty")
        tap(app, "addMedication")
        shoot("61-add-empty", after: 0.8)
        scroll(app); shoot("61-add-list-p1")
        let search = app.textFields["medSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.tap(); search.typeText("lisin")
        shoot("62-add-search-lisin", after: 0.6)
        search.tap(); search.press(forDuration: 1.0); if app.menuItems["Select All"].exists { app.menuItems["Select All"].tap() }; search.typeText("zzzz")
        shoot("62-add-no-match", after: 0.6)
        if app.buttons["Cancel"].exists { }
        tap(app, "voiceButton")
        shoot("63-voice-tapped", after: 0.4)
        dismissSystemAlert("63-speech-permission", prefer: ["OK", "Allow"])
        dismissSystemAlert("63-mic-permission", prefer: ["Allow", "OK"])
        shoot("64-listening", after: 0.8)
        Thread.sleep(forTimeInterval: 2.5)
        shoot("64-after-listening")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'listen' OR label CONTAINS[c] 'hear' OR label CONTAINS[c] 'microphone' OR label CONTAINS[c] 'speech'")).firstMatch.exists, "Voice UI gave no feedback")
    }

    func test09_Schedules() {
        // Today with a weekly shot due, a weekly pill and a 13-week shot coming up, and two as-needed medicines.
        let app = launch(screen: "today", seed: "schedules")
        scrollTour(app, "80-today-schedules", pages: 3)
        XCTAssertTrue(app.descendants(matching: .any)["comingup-methotrexate"].firstMatch.waitForExistence(timeout: 3), "Weekly medicine missing from Coming up")
        // Inside the minimum gap: Pip asks before logging.
        tap(app, "prn-take-hydrocodone_acetaminophen")
        let warning = app.staticTexts["Too soon for your label"].firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 6), "No warning for a dose inside the minimum gap")
        shoot("82-prn-too-soon", after: 0.4)
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.waitForExistence(timeout: 3) { cancel.tap() }
        Thread.sleep(forTimeInterval: 0.8)
        // Inside the limits: it just logs.
        let ibu = app.descendants(matching: .any)["prn-take-ibuprofen"].firstMatch
        XCTAssertTrue(ibu.waitForExistence(timeout: 4), "As-needed row missing")
        var tries = 0
        while !ibu.isHittable && tries < 3 { scroll(app); tries += 1 }
        ibu.tap()
        shoot("81-prn-logged", after: 0.8)
        XCTAssertTrue(app.descendants(matching: .any)["prn-undo-ibuprofen"].firstMatch.waitForExistence(timeout: 3), "Undo missing after an as-needed dose")
        // At the daily limit: a different warning.
        tap(app, "prn-take-tizanidine")
        XCTAssertTrue(app.staticTexts["That's over your daily limit"].firstMatch.waitForExistence(timeout: 6), "No warning at the daily limit")
        shoot("82b-prn-at-limit", after: 0.4)
        if app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Cancel"].firstMatch.tap() }
        Thread.sleep(forTimeInterval: 0.8)
        // Acetaminophen from Tylenol and Norco together.
        tap(app, "prn-take-acetaminophen")
        XCTAssertTrue(app.staticTexts["That's a lot of acetaminophen"].firstMatch.waitForExistence(timeout: 6), "No acetaminophen total warning across products")
        shoot("82c-prn-acetaminophen", after: 0.4)
        if app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 3) { app.buttons["Cancel"].firstMatch.tap() }
        Thread.sleep(forTimeInterval: 0.8)

        let w = launch(screen: "med:tirzepatide", seed: "schedules")
        shoot("83-weekly-detail-p0", after: 0.8)
        XCTAssertTrue(w.descendants(matching: .any)["frequencyChip"].firstMatch.waitForExistence(timeout: 3), "Weekly medicine should say how often")
        scroll(w); shoot("83-weekly-detail-p1")
        let m = launch(screen: "med:methotrexate", seed: "schedules")
        shoot("84-methotrexate-p0", after: 0.8)
        XCTAssertTrue(m.descendants(matching: .any)["nextDose"].firstMatch.waitForExistence(timeout: 3), "Weekly medicine should show its next dose on other days")
        scroll(m); shoot("84-methotrexate-p1")
        let n = launch(screen: "med:hydrocodone_acetaminophen", seed: "schedules")
        shoot("85-prn-detail-p0", after: 0.8)
        XCTAssertTrue(n.descendants(matching: .any)["prn-detail-take"].firstMatch.waitForExistence(timeout: 3), "As-needed detail card missing")
        scroll(n); shoot("85-prn-detail-p1")
        scroll(n); shoot("85-prn-detail-p2")
        let limits = n.descendants(matching: .any)["section-Timing and limits"].firstMatch
        if limits.waitForExistence(timeout: 3) {
            var t = 0
            while !limits.isHittable && t < 4 { scroll(n); t += 1 }
            limits.tap(); shoot("85-prn-timing-limits", after: 0.6)
        }
        for i in 3...6 { scroll(n); shoot("85-prn-detail-p\(i)") }
        let mtxCard = launch(screen: "med:methotrexate", seed: "schedules")
        for i in 0...5 { if i > 0 { scroll(mtxCard) }; shoot("84b-methotrexate-scroll-p\(i)", after: i == 0 ? 0.8 : 0) }
        let list = launch(screen: "meds", seed: "schedules")
        scrollTour(list, "86-meds-schedules", pages: 1)
    }

    func test10_AddNewMedicines() {
        let cases: [(query: String, id: String, shot: String, expect: String?)] = [
            ("adderal", "amphetamine_dextroamphetamine", "87-add-adderall", nil),
            ("methotrexate", "methotrexate", "88-add-methotrexate", "weeklyCallout"),
            ("plan b", "levonorgestrel_emergency", "89-add-planb", "limitHours"),
            ("depo", "medroxyprogesterone_injection", "90-add-depo", "lastShotConfirm"),
            ("xanax", "alprazolam", "91-add-xanax", "schedule-asNeeded"),
            ("fosamax", "alendronate", "92-add-fosamax", "schedule-weekly"),
        ]
        for c in cases {
            let app = launch(screen: "meds", seed: "fresh")
            tap(app, "addMedication")
            let search = app.textFields["medSearch"]
            XCTAssertTrue(search.waitForExistence(timeout: 4))
            search.tap(); search.typeText(c.query)
            shoot("\(c.shot)-search", after: 0.7)
            tap(app, "result-\(c.id)")
            shoot("\(c.shot)-p0", after: 0.9)
            scroll(app); shoot("\(c.shot)-p1")
            if let e = c.expect {
                let el = app.descendants(matching: .any)[e].firstMatch
                XCTAssertTrue(el.waitForExistence(timeout: 3), "\(c.id) setup is missing \(e)")
            }
            scroll(app); shoot("\(c.shot)-p2")
        }
    }

    func test08_Settings() {
        let app = launch(screen: "settings", seed: "typical")
        scrollTour(app, "70-settings", pages: 2)
        let app2 = launch(screen: "med:isotretinoin", seed: "typical")
        tap(app2, "editMedication")
        shoot("71-edit-p0", after: 0.9)
        scroll(app2); shoot("71-edit-p1")
        scroll(app2); shoot("71-edit-p2")
    }
}
