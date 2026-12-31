import XCTest
import Testing
import SwiftData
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
        XCTAssertEqual(Phase(first, 9).next, "Rotation de pré-infusion")
        XCTAssertEqual(Phase(first, 120).stage, "Rotation finale")
        XCTAssertEqual(Phase(first, 119).next, "Rotation finale")
        XCTAssertEqual(Phase(first, 15).motion, .soak)
        XCTAssertEqual(Phase(first, 42).remaining, 3)
        XCTAssertEqual(Phase(first, 45).delta, 50)
        XCTAssertEqual(Phase(first, 45).target, 100)
        XCTAssertEqual(Phase(first, 60).motion, .soak)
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

struct NotebookBackupTests {
    @Test func customGrinderRoundTrip() throws {
        var book = Library.sample
        book.equipment[0].name = "Moulin électrique"
        book.equipment[0].grinderMode = .custom
        book.equipment[0].setting = "3,5"
        var recipe = book.recipes[0]
        recipe.adapt(to: book.equipment[0])
        recipe.grindSetting = "4,2"
        recipe.adapt(to: book.equipment[0])
        book.cups[0].recipe = recipe
        book.bags[0].photo = Data([1, 2, 3])
        let restored = try Library.decode(JSONEncoder().encode(book))
        #expect(restored.bags == book.bags)
        #expect(restored.cups == book.cups)
        #expect(restored.cups[0].recipe.grindLabel == "4,2")
        #expect(restored.equipment[0].defaultSetting == "3,5")
        #expect(restored.cups[0].advice.change == 0)
    }

    @Test func legacyAndGroundCoffee() throws {
        let book = try Library.decode(JSONEncoder().encode(Library()))
        var grinder = book.equipment[0]
        var recipe = book.recipes[0]
        #expect(grinder.mode == .k6)
        #expect(recipe.grindLabel == "95 clics")
        grinder.grinderMode = .ground
        recipe.adapt(to: grinder)
        #expect(recipe.grindLabel == "Déjà moulu")
        recipe.adapt(to: book.equipment[0])
        #expect(recipe.grindLabel == "95 clics")
    }
}


struct PourGuidanceTests {
    @Test func timedPourAndWait() throws {
        var recipe = Recipe()
        recipe.steps = [Action(time: 0, seconds: 15, weight: 75), Action(time: 20), Action(time: 40, weight: 200)]
        let plan = try #require(recipe.pour(at: 0))
        #expect(plan.rate == 5)
        #expect(plan.wait == 25)
        #expect(Phase(recipe, 14).motion == .bloom)
        #expect(Phase(recipe, 15).motion == .soak)
        #expect(Phase(recipe, 20).motion == .swirl)
        #expect(Phase(recipe, 40).delta == 125)
        #expect(recipe.pour(at: 2)?.wait == nil)
        #expect(recipe.scaled(to: 30).pour(at: 0)?.rate == 10)
        recipe.steps[0].seconds = 21
        #expect(!recipe.valid)
        recipe.steps[0].seconds = 0
        #expect(!recipe.valid)
    }

    @Test func newCoffeeRefreshesAutomaticTargets() throws {
        var book = Library.sample
        var recipe = Recipe()
        recipe.configurePour(using: book, bagID: book.bags[0].id)
        #expect(recipe.pour(at: 1)?.height == 6)
        book.bags[0].roast = "Foncée"
        recipe.configurePour(using: book, bagID: book.bags[0].id)
        #expect(recipe.pour(at: 1)?.height == 3)
        recipe.steps[1].height = 8
        #expect(recipe.pour(at: 1)?.height == 8)
    }

    @Test func notebookRetainsTechnique() throws {
        var book = Library.sample
        var cup = book.cups[0]
        cup.recipe.steps[0].route = .circles
        cup.recipe.steps[0].height = 4
        cup.bed = .muddy
        cup.flavors = ["Amer"]
        let original = cup.advice.text
        cup.flavors = ["Équilibré"]
        #expect(cup.advice.text != original)
        cup.observed = [cup.recipe.steps[0].id: ObservedPour(grams: 48, seconds: 12, height: 3, route: .spiral)]
        book.cups[0] = cup
        let restored = try Library.decode(JSONEncoder().encode(book))
        #expect(restored.cups[0] == cup)
    }
}


struct BagReviewTests {
    @Test func coachUsesRatedCupsOnly() throws {
        let book = Library.sample
        let bag = book.bags[0]
        var history = Array(book.cups.filter { $0.bagID == bag.id }.prefix(4))
        for index in history.indices {
            history[index].scores[0] = index
            history[index].flavors = ["Amer"]
            history[index].recipe.temperature = 96
        }
        let review = try #require(BagReview(history: history, bagID: bag.id))
        #expect(review.ratings == "3/5 → 2/5 → 1/5")
        #expect(review.trial?.temperature == 94)
        #expect(review.instructions.contains("94"))
        history[0].scores[0] = 5
        history[0].flavors = ["Équilibré"]
        history[0].notes = "Très bon avec le petit déjeuner"
        let improved = try #require(BagReview(history: history, bagID: bag.id))
        #expect(improved.trial == nil)
        #expect(improved.modelInput.contains(history[0].notes))
        #expect(!improved.instructions.contains(history[0].notes))
        history[0].scores[0] = 0
        history[1].scores[0] = 0
        #expect(BagReview(history: history, bagID: bag.id) == nil)
    }

    @Test func threeCupsFromOneBag() throws {
        var book = Library.sample
        book.cups = Array(book.cups.prefix(4))
        let id = try #require(book.bags.first?.id)
        for i in book.cups.indices {
            book.cups[i].flavors = ["Amer"]
            book.cups[i].recipe.temperature = 96
        }
        let draft = book.cups.removeFirst()
        #expect(BagReview(history: book.cups, bagID: id) == nil)
        #expect(BagReview(history: book.cups, bagID: nil) == nil)
        let review = try #require(BagReview(history: book.cups, bagID: id, draft: draft))
        #expect(review.bitter == 3)
        #expect(review.trial?.temperature == 94)
        #expect(review.trial?.steps == draft.recipe.steps)
        var edited = draft
        edited.flavors = ["Équilibré"]
        let changed = try #require(BagReview(history: [draft] + book.cups, bagID: id, draft: edited))
        #expect(changed.bitter == 2)
        #expect(changed.trial == nil)
    }

    @Test @MainActor func waterSurvivesBackup() throws {
        let store = Store()
        var cup = store.book.cups[0]
        cup.waterSource = "  Ma source  "
        store.update(cup)
        cup.waterSource = "ma source"
        store.update(cup)
        let restored = try Library.decode(JSONEncoder().encode(store.book))
        #expect(restored.customWaters == ["Ma source"])
        #expect(restored.cups[0].waterSource == "Ma source")
        #expect(restored.cups[1].waterSource == nil)
    }
}

struct ExtractionTimelineTests {
    @Test func oneCupScheduleAndLegacySwirls() throws {
        let reference = Recipe.originals[0]
        let pour = try #require(reference.pour(at: 2))
        #expect(pour.start == 45)
        #expect(pour.end == 60)
        #expect(pour.amount == 50)
        #expect(pour.total == 100)
        #expect(pour.wait == 10)
        #expect(pour.rate == 50.0 / 15)
        #expect(Phase(reference, 13).motion == .swirl)
        #expect(Phase(reference, 13).remaining == 2)
        #expect(Phase(reference, 60).delta == 0)
        #expect(Phase(reference, 60).target == 100)
        var legacy = reference
        legacy.steps[1].seconds = nil
        legacy.steps[2].seconds = nil
        #expect(Phase(legacy, 13).motion == .soak)
        #expect(Phase(legacy, 55).motion == .soak)
    }

    @Test func allBoundariesStayOrdered() {
        for recipe in Recipe.originals {
            var previous = 0
            for second in 0..<recipe.latest {
                let phase = Phase(recipe, second)
                #expect(phase.remaining > 0)
                #expect(phase.boundary == second + phase.remaining)
                #expect(phase.target >= previous && phase.target <= recipe.water)
                #expect(phase.isPouring == (phase.delta > 0))
                previous = phase.target
            }
            #expect(Phase(recipe, recipe.latest + 300).remaining == 0)
        }
    }

    @Test func interruptedClockResumesAtCurrentGesture() throws {
        let origin = Date(timeIntervalSinceReferenceDate: 1000)
        var session = Session(recipe: Recipe.originals[0], origin: origin)
        session.toggle(origin.addingTimeInterval(47.25))
        let encoded = try JSONEncoder().encode(session)
        session = try JSONDecoder().decode(Session.self, from: encoded)
        let resume = origin.addingTimeInterval(3600.25)
        #expect(session.elapsed(resume) == 47)
        session.toggle(resume)
        #expect(session.elapsed(resume.addingTimeInterval(12.75)) == 60)
        #expect(Phase(session.recipe, session.elapsed(resume.addingTimeInterval(12.75))).motion == .soak)
    }

    @Test func invalidDraftAndExtremeInputsDoNotOverflow() {
        var recipe = Recipe()
        recipe.dose = 0
        #expect(!recipe.scaled(to: 15).valid)
        recipe.dose = 15
        recipe.steps[0].weight = .max
        #expect(!recipe.scaled(to: 40).valid)
        #expect(!recipe.scaled(to: .max).valid)
    }
}


struct ExchangeTests {
    private let grinder = Equipment.defaults[0]

    @Test func promptsProduceEditableNewRecords() throws {
        let json = ExchangeKind.recipe.example
        let fenced = "```json\n" + json + "\n```"
        guard case .recipe(let recipe) = try ExchangeDraft.parse(fenced, kind: .recipe, grinder: grinder),
              case .recipe(let copy) = try ExchangeDraft.parse(json, kind: .recipe, grinder: grinder),
              case .coffee(let bag) = try ExchangeDraft.parse(ExchangeKind.coffee.example, kind: .coffee, grinder: grinder)
        else { Issue.record("Type de fiche incorrect"); return }
        #expect(recipe.id != copy.id)
        #expect(recipe.steps[0].id != copy.steps[0].id)
        #expect(recipe.pour(at: 2)?.rate == 5)
        #expect(Phase(recipe, 11).motion == .swirl)
        #expect(bag.state == .sealed)
        #expect(bag.price == 14.5)
        #expect(bag.roasted != nil)
        #expect(bag.valid && recipe.valid)
    }

    @Test func rejectsInvalidDocuments() {
        let recipe = ExchangeKind.recipe.example
        for input in ["", "[]", ExchangeKind.coffee.example, String(repeating: "a", count: 65537),
                      recipe.replacingOccurrences(of: "150", with: "40"),
                      recipe.replacingOccurrences(of: "\"a_s\":10", with: "\"a_s\":9"),
                      recipe.replacingOccurrences(of: "180", with: "9223372036854775807"),
                      recipe.replacingOccurrences(of: "spirale", with: "inconnu")] {
            #expect(throws: ExchangeError.self) {
                try ExchangeDraft.parse(input, kind: .recipe, grinder: grinder)
            }
        }
        let coffee = ExchangeKind.coffee.example
        for input in [coffee.replacingOccurrences(of: "2026-03-15", with: "2026-02-31"),
                      coffee.replacingOccurrences(of: "14.5", with: "-1"),
                      coffee.replacingOccurrences(of: "\"reste_g\":250", with: "\"reste_g\":300")] {
            #expect(throws: ExchangeError.self) {
                try ExchangeDraft.parse(input, kind: .coffee, grinder: grinder)
            }
        }
    }

    @Test func customMillAndMinimalCoffee() throws {
        var grinder = self.grinder
        grinder.grinderMode = .custom
        grinder.name = "Autre moulin"
        let recipe = ExchangeKind.recipe.example.replacingOccurrences(of: "\"clics_k6\":95", with: "\"reglage\":\"3,5\"")
        let coffee = #"{"type":"cafe","nom":"Café","poids_g":200}"#
        guard case .recipe(let r) = try ExchangeDraft.parse(recipe, kind: .recipe, grinder: grinder),
              case .coffee(let b) = try ExchangeDraft.parse(coffee, kind: .coffee, grinder: grinder)
        else { Issue.record("Import impossible"); return }
        #expect(r.grindSetting == "3,5")
        #expect(b.remaining == 200)
        #expect(b.state == .open)
    }
}

@MainActor
struct PersistenceTests {
    @Test func finishReopenRestoreAndErase() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Notebook.self, configurations: config)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = Store(context: ModelContext(container), defaults: defaults)
        let bag = Bag(name: "Test", remaining: 30)
        store.book.bags = [bag]
        store.book.quickStart = true
        store.book.favoriteRecipeIDs = [store.selected.id]
        store.prepare(store.selected, with: bag.id)
        let session = Session(recipe: store.selected, bagID: bag.id)
        store.session = session
        let resumed = Store(context: ModelContext(container), defaults: defaults)
        #expect(resumed.session?.id == session.id)
        #expect(resumed.finish())
        #expect(!resumed.finish())
        defaults.set(try JSONEncoder().encode(session), forKey: "extraction")
        let reopened = Store(context: ModelContext(container), defaults: defaults)
        #expect(reopened.session == nil)
        #expect(reopened.book.cups.count == 1)
        #expect(reopened.book.bags.first?.remaining == 15)
        #expect(reopened.book.quickStart == true)
        #expect(reopened.book.favoriteRecipeIDs?.contains(session.recipe.id) == true)
        reopened.eraseLocalData()
        let clean = Store(context: ModelContext(container), defaults: defaults)
        #expect(clean.book.cups.isEmpty && clean.book.bags.isEmpty && !clean.hasNotebook)
    }

    @Test func corruptNotebookIsPreserved() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Notebook.self, configurations: config)
        let context = ModelContext(container)
        let damaged = Data("invalid".utf8)
        context.insert(Notebook(contents: damaged))
        try context.save()
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = Store(context: context, defaults: defaults)
        #expect(!store.loaded)
        store.book = Library.sample
        #expect(store.unreadableContents == damaged)
        store.recover(from: Library())
        #expect(store.loaded)
        let rows = try context.fetch(FetchDescriptor<Notebook>())
        #expect(rows.count == 2 && rows.contains { $0.contents == damaged })
    }

    @Test func closedBagAndInvalidObservation() throws {
        var book = Library.sample
        let bag = try #require(book.bags.last)
        let cup = book.record(Session(recipe: book.recipes[0], bagID: bag.id), at: .now)
        #expect(cup.bagID == nil)
        #expect(book.bags.last?.remaining == bag.remaining)
        book.cups[0].observed = [UUID(): ObservedPour(grams: -1)]
        let data = try JSONEncoder().encode(book)
        #expect(throws: CocoaError.self) { try Library.decode(data) }
    }
}
