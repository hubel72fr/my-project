import XCTest
@testable import Balance

final class BalanceTests: XCTestCase {
    func testSchedules() {
        let originals = Recipe.originals
        XCTAssertTrue(originals.allSatisfy(\.valid))
        XCTAssertEqual(originals.map(\.water), [250,200,250])
        XCTAssertEqual(originals.map(\.latest), [180,150,180])
        let first = originals[0]
        XCTAssertEqual(Phase(first, 9).motion, .bloom)
        XCTAssertEqual(Phase(first, 10).motion, .swirl)
        XCTAssertEqual(Phase(first, 13).motion, .soak)
        XCTAssertEqual(Phase(first, 42).remaining, 3)
        XCTAssertEqual(Phase(first, 45).delta, 50)
        XCTAssertEqual(Phase(first, 45).target, 100)
        XCTAssertEqual(Phase(first, 55).motion, .soak)
        XCTAssertEqual(Phase(first, 123).motion, .drain)
        XCTAssertEqual(Phase(originals[1], 135).remaining, 15)
        XCTAssertEqual(Phase(originals[2], 40).delta, 110)
    }

    func testScaling() {
        let base = Recipe.originals[0]
        XCTAssertEqual(base.scaled(to: 18).steps.compactMap(\.weight), [60,120,180,240,300])
        for r in Recipe.originals {
            for n in 5...40 {
                let scaled = r.scaled(to: n)
                XCTAssertTrue(scaled.valid)
                XCTAssertEqual(scaled.steps.map(\.time), r.steps.map(\.time))
                XCTAssertEqual(Double(scaled.water), Double(r.water*n)/Double(r.dose), accuracy: 0.5)
            }
        }
        XCTAssertEqual(base.turns, "1 tour + 35 clics")
    }

    func testPauseCorrectionRestore() throws {
        let date = Date()
        var session = Session(recipe: Recipe.originals[0], origin: date)
        session.toggle(date.addingTimeInterval(10))
        session.correct(5, at: date.addingTimeInterval(50))
        let data = try JSONEncoder().encode(session)
        session = try JSONDecoder().decode(Session.self, from: data)
        XCTAssertEqual(session.elapsed(date.addingTimeInterval(60)), 15)
        session.toggle(date.addingTimeInterval(60))
        XCTAssertEqual(session.elapsed(date.addingTimeInterval(90)), 45)
        session.correct(-60, at: date.addingTimeInterval(90))
        XCTAssertEqual(session.elapsed(date.addingTimeInterval(90)), 0)
    }

    func testStockAndBackup() throws {
        var book = Library()
        book.bags = [Bag(name: "Éthiopie", remaining: 15)]
        let session = Session(recipe: book.recipes[0], bagID: book.bags[0].id)
        _ = book.record(session, at: .now)
        _ = book.record(session, at: .now)
        XCTAssertEqual(book.cups.count, 1)
        book.cups[0].scores[0] = 4
        let restored = try Library.decode(JSONEncoder().encode(book))
        XCTAssertEqual(restored.bags.first?.remaining, 0)
        XCTAssertEqual(restored.bags.first?.state, .empty)
        XCTAssertEqual(restored.cups.first?.rating, 4)
        book.cups[0].scores = []
        XCTAssertThrowsError(try Library.decode(JSONEncoder().encode(book)))
        book = Library()
        book.recipes[0].steps[0].weight = 200
        XCTAssertThrowsError(try Library.decode(JSONEncoder().encode(book)))
    }

    func testAdvice() {
        var cup = Library.sample.cups[0]
        cup.scores[0] = 3
        cup.flavors = ["Acide"]
        XCTAssertEqual(cup.advice.change, -4)
        cup.flavors = ["Amer"]
        XCTAssertEqual(cup.advice.change, 4)
        cup.flavors.insert("Faible")
        XCTAssertEqual(cup.advice.change, 0)
    }
}
