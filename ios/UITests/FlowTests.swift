import XCTest

final class FlowTests: XCTestCase {
    func testWelcomeWithGroundCoffee() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        app.tabBars.buttons["Réglages"].tap()
        app.buttons["Découvrir Balance et choisir mon matériel"].firstMatch.tap()
        let next = app.buttons["Continuer"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        app.buttons["Café déjà moulu"].firstMatch.tap()
        next.tap()
        app.buttons["Enregistrer et ouvrir Balance"].firstMatch.tap()
        app.tabBars.buttons["Préparer"].tap()
        app.buttons["Préparer ce café"].firstMatch.tap()
        next.tap()
        next.tap()
        XCTAssertTrue(app.staticTexts["Prépare le filtre"].firstMatch.waitForExistence(timeout: 5))
    }

    func testDeleteJournalCup() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        app.tabBars.buttons["Journal"].tap()
        let rows = app.buttons.matching(identifier: "journalCup")
        let first = rows.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        app.swipeUp()
        let visible = try XCTUnwrap(rows.allElementsBoundByIndex.first {
            $0.isHittable && $0.frame.midY > app.frame.height * 0.25 && $0.frame.midY < app.frame.height * 0.82
        })
        let firstLabel = visible.label
        let target = rows.matching(NSPredicate(format: "label == %@", firstLabel)).firstMatch
        let remove = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Supprimer'")).firstMatch
        XCTAssertTrue(target.exists)
        target.swipeLeft(velocity: .slow)
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 4), app.debugDescription)
        app.alerts.buttons["Annuler"].firstMatch.tap()
        XCTAssertTrue(target.exists)
        target.swipeLeft(velocity: .slow)
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        app.alerts.buttons["Supprimer la tasse"].firstMatch.tap()
        let removed = NSPredicate(format: "exists == false")
        let check = XCTNSPredicateExpectation(predicate: removed, object: target)
        XCTAssertEqual(XCTWaiter.wait(for: [check], timeout: 5), .completed)
    }

    func testPreparation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        func capture(_ name: String) {
            let item = XCTAttachment(screenshot: app.screenshot())
            item.name = name
            item.lifetime = .keepAlways
            add(item)
        }
        func tap(_ name: String) {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), name)
            button.tap()
        }
        for tab in ["Cafés","Journal","Réglages","Préparer"] {
            app.tabBars.buttons[tab].tap()
            capture(tab)
        }
        tap("Préparer ce café")
        for index in 1...12 {
            capture("Étape \(index)")
            tap("Continuer")
        }
        tap("Lancer le chrono")
        tap("Pause")
        capture("Pause")
        tap("+ 5 s")
        tap("Reprendre")
        tap("Terminer et noter")
        tap("Confirmer la fin")
        XCTAssertTrue(app.navigationBars["Dégustation"].waitForExistence(timeout: 5))
        capture("Dégustation")
        tap("Enregistrer")
    }

    func testCoffeeImportReview() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        app.tabBars.buttons["Cafés"].tap()
        app.buttons["Importer un café"].firstMatch.tap()
        let input = app.descendants(matching: .any)["exchangeInput"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText(#"{"type":"cafe","nom":"Kivu","poids_g":200}"#)
        app.buttons["Vérifier la fiche"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Fiche café"].waitForExistence(timeout: 5))
        app.buttons["Enregistrer"].firstMatch.tap()
        let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kivu'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
    }
}
