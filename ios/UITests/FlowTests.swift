import XCTest

final class FlowTests: XCTestCase {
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
        XCTAssertTrue(app.navigationBars["Dégustation"].waitForExistence(timeout: 5))
        capture("Dégustation")
        tap("Enregistrer")
    }
}
