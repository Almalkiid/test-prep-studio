import XCTest

/// Goes through the sample as a person would. Pictures of each screen are kept with the results.
final class PracticeTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-sampleOnly"]
        if ProcessInfo.processInfo.environment["BIG"] == "1" {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXL"]
        }
        // TEST_RUNNER_OPEN=1 opens a foldable iPhone, 0 closes it
        if let open = ProcessInfo.processInfo.environment["OPEN"] {
            XCUIDevice.shared.hinge?.angle = open == "1" ? 180 : 0
            Thread.sleep(forTimeInterval: 2.5)
        }
        app.launch()
    }
    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
    private func tap(_ name: String, scrolls: Bool = false) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 8), name)
        // Out from under the button at the bottom
        let bottom = app.windows.firstMatch.frame.maxY - 130
        for _ in 0..<8 where !button.isHittable || (scrolls && button.frame.maxY > bottom) { app.swipeUp(velocity: .slow) }
        button.tap()
    }

    func testPracticeTheWholeSample() {
        XCTAssertTrue(app.staticTexts["Test Prep Studio"].waitForExistence(timeout: 15))
        picture("1 first screen")
        tap("Try a sample first")
        XCTAssertTrue(app.staticTexts["12 questions left"].waitForExistence(timeout: 5))
        picture("2 subject")
        tap("Choose questions")
        XCTAssertTrue(app.staticTexts["Topics"].waitForExistence(timeout: 5))
        tap("How many questions: 5")
        picture("3 choices")
        tap("Start 5 questions")

        for n in 1...5 {
            XCTAssertTrue(app.navigationBars["\(n) of 5"].waitForExistence(timeout: 5))
            if n == 2 { tap("Unsure") }
            // The second is left blank, and the app must ask for it before it submits
            if n != 2 { tap("A. ") }
            if n == 1 { picture("4 question") }
            if n < 5 { Thread.sleep(forTimeInterval: 0.6); tap("Next") }
        }
        Thread.sleep(forTimeInterval: 0.6)
        tap("1 left to answer")
        XCTAssertTrue(app.navigationBars["2 of 5"].waitForExistence(timeout: 5))

        // Closing keeps the set
        tap("Close")
        tap("Continue")
        XCTAssertTrue(app.navigationBars["2 of 5"].waitForExistence(timeout: 5))
        tap("B. ")
        tap("Question 2 of 5")
        XCTAssertTrue(app.buttons["Question 5, answered"].waitForExistence(timeout: 5))
        picture("4b every question")
        app.buttons["Question 5, answered"].tap()
        XCTAssertTrue(app.navigationBars["5 of 5"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        // A double tap must stop at the results
        app.buttons["Submit 5 answers"].firstMatch.doubleTap()
        XCTAssertTrue(app.navigationBars["Results"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["To review"].exists)
        picture("5 results")

        tap("Close")
        XCTAssertTrue(app.staticTexts["7 questions left"].waitForExistence(timeout: 5))
        picture("6 after one set")
        // The first page starts a set too, and its card leads back here
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Keep going'")).firstMatch.waitForExistence(timeout: 5))
        picture("6b first page")
        tap("Next 5 questions")
        XCTAssertTrue(app.navigationBars["1 of 5"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1) // Until it has slid in
        tap("Close")
        XCTAssertTrue(app.navigationBars["1 of 5"].waitForNonExistence(timeout: 5))
        tap("Keep going")
        XCTAssertTrue(app.staticTexts["7 questions left"].waitForExistence(timeout: 5))
        tap("Retest my mistakes")
        // How many are waiting depends on which questions were picked
        let retest = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH '1 of '")).firstMatch
        XCTAssertTrue(retest.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1) // Until it has slid in
        tap("Close")
        XCTAssertTrue(retest.waitForNonExistence(timeout: 5))
        tap("Numbers", scrolls: true)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Fractions'")).firstMatch.waitForExistence(timeout: 5))
        picture("7 topics")
        app.buttons["BackButton"].firstMatch.tap() // On an open foldable it is outside the navigation bar
        tap("Settings")
        XCTAssertTrue(app.staticTexts["Backup"].waitForExistence(timeout: 5))
        picture("8 settings")
        tap("Remove this subject")
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 5))
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Test Prep Studio"].waitForExistence(timeout: 5))
    }

    func testAIQuestionsCannotJoinARealBank() {
        tap("Try a sample first")
        app.buttons["BackButton"].firstMatch.tap() // On an open foldable it is outside the navigation bar
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start here'")).firstMatch.waitForExistence(timeout: 5))
        picture("9 subjects")
        tap("New subject")
        tap("Create from a book")
        let name = app.textFields["For example, CFA Level 1"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("sample")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'a real question bank'")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["1. Copy the instructions"].isEnabled)
        picture("10 create")
    }
}
