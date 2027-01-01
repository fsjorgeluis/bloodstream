import XCTest
@testable import Bloodstream

final class ShellModelTests: XCTestCase {
    private func sampleApp(title: String = "Terminal", path: String = "/System/Applications/Utilities/Terminal.app") throws -> AppResult {
        let json = """
        {"id":"app:\(path)","kind":"app","title":"\(title)","subtitle":"Utilities","path":"\(path)","score":115,"actions":["open"],"defaultAction":"open"}
        """
        return try JSONDecoder().decode(AppResult.self, from: Data(json.utf8))
    }

    func testDTOsDecodeEnginePayloads() throws {
        let queryJSON = """
        {"items":[{"id":"app:/System/Applications/Utilities/Terminal.app","kind":"app","title":"Terminal","subtitle":"Utilities","path":"/System/Applications/Utilities/Terminal.app","score":115,"actions":["open"],"defaultAction":"open"}]}
        """
        let payload = try JSONDecoder().decode(QueryResultPayload.self, from: Data(queryJSON.utf8))
        XCTAssertEqual(payload.items.count, 1)
        let item = payload.items[0]
        XCTAssertEqual(item.id, "app:/System/Applications/Utilities/Terminal.app")
        XCTAssertEqual(item.kind, "app")
        XCTAssertEqual(item.title, "Terminal")
        XCTAssertEqual(item.subtitle, "Utilities")
        XCTAssertEqual(item.path, "/System/Applications/Utilities/Terminal.app")
        XCTAssertEqual(item.score, 115)
        XCTAssertEqual(item.actions, ["open"])
        XCTAssertEqual(item.defaultAction, "open")

        let actionJSON = """
        {"effect":{"kind":"open","value":"/System/Applications/Utilities/Terminal.app"}}
        """
        let action = try JSONDecoder().decode(ActionResultPayload.self, from: Data(actionJSON.utf8))
        XCTAssertEqual(action.effect, ActionEffect(kind: "open", value: "/System/Applications/Utilities/Terminal.app"))

        let helloJSON = """
        {"protocol":1,"engineVersion":"\(ProjectVersions.current.product)","bloodVersion":"\(ProjectVersions.current.blood)"}
        """
        let hello = try JSONDecoder().decode(HelloResult.self, from: Data(helloJSON.utf8))
        XCTAssertEqual(hello, HelloResult(majorProtocol: 1, engineVersion: ProjectVersions.current.product, bloodVersion: ProjectVersions.current.blood))

        let empty = try JSONDecoder().decode(EmptyResult.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, EmptyResult())
    }

    func testQuerySessionTracksGenerationAndDiscardsStaleResponses() throws {
        let session = QuerySession()
        XCTAssertEqual(session.displayState, .blank)
        XCTAssertNil(session.textChanged(""))
        XCTAssertNil(session.textChanged("   "))
        XCTAssertEqual(session.displayState, .blank)

        let first = session.textChanged("cal")
        XCTAssertEqual(first, QueryUpdate(generation: 3, text: "cal"))
        let second = session.textChanged("term")
        XCTAssertEqual(second, QueryUpdate(generation: 4, text: "term"))
        XCTAssertEqual(session.currentRequest(), QueryUpdate(generation: 4, text: "term"))

        let staleItems = [try sampleApp(title: "Calculator", path: "/System/Applications/Calculator.app")]
        let previousItems = [try sampleApp(title: "Calendar", path: "/System/Applications/Calendar.app")]
        let latestItems = [try sampleApp()]
        XCTAssertTrue(session.accept(generation: second!.generation, items: previousItems))
        let update = session.textChanged("term2")
        XCTAssertEqual(update, QueryUpdate(generation: 5, text: "term2"))
        XCTAssertEqual(session.results, previousItems)
        XCTAssertEqual(session.displayState, .results)

        XCTAssertTrue(session.accept(generation: 4, items: staleItems) == false)
        XCTAssertEqual(session.results, previousItems)
        XCTAssertEqual(session.displayState, .results)

        XCTAssertTrue(session.accept(generation: update!.generation, items: latestItems))
        XCTAssertEqual(session.results, latestItems)
        XCTAssertEqual(session.displayState, .results)
        XCTAssertEqual(session.currentRequest(), QueryUpdate(generation: 5, text: "term2"))

        XCTAssertTrue(session.accept(generation: update!.generation, items: []))
        XCTAssertEqual(session.displayState, .noResults)
        XCTAssertTrue(session.results.isEmpty)

        XCTAssertNil(session.textChanged("   "))
        XCTAssertEqual(session.displayState, .blank)
        XCTAssertNil(session.currentRequest())
        XCTAssertFalse(session.accept(generation: update!.generation, items: latestItems))
        XCTAssertEqual(session.displayState, .blank)
    }

    func testSelectionBoundsAndNoResultsState() throws {
        XCTAssertNil(PanelSelection.clamped(current: 0, delta: 1, count: 0))
        XCTAssertEqual(PanelSelection.clamped(current: -1, delta: 1, count: 3), 0)
        XCTAssertEqual(PanelSelection.clamped(current: 0, delta: 1, count: 3), 1)
        XCTAssertEqual(PanelSelection.clamped(current: 2, delta: 1, count: 3), 2)
        XCTAssertEqual(PanelSelection.clamped(current: 0, delta: -1, count: 3), 0)

        let session = QuerySession()
        let blankPresentation = PanelPresentation.make(session: session, engineUnavailable: false)
        XCTAssertEqual(blankPresentation.content, .emptyQuery)
        XCTAssertFalse(blankPresentation.hasListArea)
        XCTAssertFalse(blankPresentation.enterEnabled)

        _ = session.textChanged("zzzz")
        XCTAssertTrue(session.accept(generation: session.generation, items: []))
        let noResults = PanelPresentation.make(session: session, engineUnavailable: false)
        XCTAssertEqual(noResults.content, .noResults(query: "zzzz"))
        XCTAssertTrue(noResults.hasListArea)
        XCTAssertFalse(noResults.enterEnabled)
        XCTAssertEqual(PanelStrings.noResultsTitle(for: "zzzz"), "No applications match “zzzz”")
        XCTAssertEqual(PanelStrings.noResultsBody, "Try a different name.")

        let resultsSession = QuerySession()
        _ = resultsSession.textChanged("term")
        XCTAssertTrue(resultsSession.accept(generation: resultsSession.generation, items: [try sampleApp()]))
        let results = PanelPresentation.make(session: resultsSession, engineUnavailable: false)
        XCTAssertEqual(results.content, .results)
        XCTAssertTrue(results.enterEnabled)
        XCTAssertEqual(FlowBarModel.hints(for: results.flowBar).map(\.isEnabled), [true, true, true])

        let unavailable = PanelPresentation.make(session: resultsSession, engineUnavailable: true)
        XCTAssertEqual(unavailable.content, .engineUnavailable)
        XCTAssertFalse(unavailable.enterEnabled)
        XCTAssertEqual(FlowBarModel.hints(for: unavailable.flowBar).map(\.isEnabled), [false, false, true])
    }

    func testEnterActionCopiesCalculatorResultsIgnoresErrorsAndKeepsAppLaunch() throws {
        let success = try JSONDecoder().decode(AppResult.self, from: Data("""
        {"id":"calc:2+2","kind":"calculator","title":"4","subtitle":"2+2","path":"","score":0,"actions":["copy"],"defaultAction":"copy","status":"ok","copyValue":"4"}
        """.utf8))
        XCTAssertEqual(SelectedResultAction.resolve(success), .copy("4"))

        let error = try JSONDecoder().decode(AppResult.self, from: Data("""
        {"id":"calc:error:1/0","kind":"calculator","title":"Division by zero","subtitle":"1/0","path":"","score":0,"actions":[],"defaultAction":"","status":"error"}
        """.utf8))
        XCTAssertEqual(SelectedResultAction.resolve(error), .none)

        let app = try sampleApp()
        XCTAssertEqual(SelectedResultAction.resolve(app), .run(id: app.id, action: "open"))
        XCTAssertEqual(PanelSelection.clamped(current: 0, delta: 1, count: 2), 1)
    }

    func testAppDefaultsResolveIsolatedSuiteAndAcceptedGeneration() throws {
        let suite = "com.bloodstream.e2e.tests.\(UUID().uuidString)"
        XCTAssertNil(AppDefaults.isolated(environment: [:]))
        let isolated = AppDefaults.resolve(environment: [AppDefaults.e2eSuiteEnvironmentKey: suite])
        XCTAssertFalse(isolated === UserDefaults.standard)
        XCTAssertNotNil(AppDefaults.isolated(environment: [AppDefaults.e2eSuiteEnvironmentKey: suite]))
        XCTAssertTrue(AppDefaults.resolve(environment: [:]) === UserDefaults.standard)

        let temporary = FileManager.default.temporaryDirectory.path
        let validEnvironment: [String: String] = [
            E2EIsolation.dataDirKey: temporary + "/bs-e2e-data-\(UUID().uuidString)",
            E2EIsolation.outDirKey: temporary + "/bs-e2e-out-\(UUID().uuidString)",
            AppDefaults.e2eSuiteEnvironmentKey: suite,
            E2EIsolation.appDirsKey: temporary + "/bs-e2e-fixture-\(UUID().uuidString)",
            E2EIsolation.fixtureAppKey: temporary + "/bs-e2e-fixture-\(UUID().uuidString)/Fixture.app",
            E2EIsolation.fixtureMarkerKey: temporary + "/bs-e2e-fixture-\(UUID().uuidString)/marker.txt",
        ]
        XCTAssertNil(E2EIsolation.validationError(environment: validEnvironment))
        var missingSuite = validEnvironment
        missingSuite.removeValue(forKey: AppDefaults.e2eSuiteEnvironmentKey)
        XCTAssertNotNil(E2EIsolation.validationError(environment: missingSuite))
        var productionSuite = validEnvironment
        productionSuite[AppDefaults.e2eSuiteEnvironmentKey] = "com.bloodstream.app"
        XCTAssertNil(AppDefaults.isolated(environment: productionSuite))
        XCTAssertNotNil(E2EIsolation.validationError(environment: productionSuite))
        var unsafeData = validEnvironment
        unsafeData[E2EIsolation.dataDirKey] = "/Users/example/Data"
        XCTAssertNotNil(E2EIsolation.validationError(environment: unsafeData))
        var unsafeOut = validEnvironment
        unsafeOut[E2EIsolation.outDirKey] = "/Users/example/out"
        XCTAssertNotNil(E2EIsolation.validationError(environment: unsafeOut))
        var unsafeFixtures = validEnvironment
        unsafeFixtures[E2EIsolation.appDirsKey] = "/Applications"
        XCTAssertNotNil(E2EIsolation.validationError(environment: unsafeFixtures))

        let session = QuerySession()
        XCTAssertEqual(session.generation, 0)
        XCTAssertEqual(session.acceptedGeneration, -1)
        _ = session.textChanged("term")
        XCTAssertEqual(session.generation, 1)
        XCTAssertEqual(session.acceptedGeneration, -1)
        XCTAssertTrue(session.accept(generation: 1, items: [try sampleApp()]))
        XCTAssertEqual(session.acceptedGeneration, 1)
        XCTAssertFalse(session.accept(generation: 0, items: []))
        XCTAssertEqual(session.acceptedGeneration, 1)
    }

    func testCanonicalCopyAndAccessibilityLabels() {
        XCTAssertEqual(PanelStrings.searchPlaceholder, "Search applications…")
        XCTAssertEqual(PanelStrings.searchAccessibilityLabel, "Search applications")
        XCTAssertEqual(PanelStrings.engineErrorTitle, "Engine unavailable")
        XCTAssertEqual(PanelStrings.engineErrorBody, "Bloodstream can’t reach its search engine. It will retry automatically.")
        XCTAssertEqual(PanelStrings.rowAccessibilityLabel(title: "Terminal", subtitle: "Utilities"), "Terminal, Utilities, application")
        XCTAssertEqual(PanelStrings.rowAccessibilityLabel(title: "Terminal", subtitle: ""), "Terminal, application")
        XCTAssertEqual(
            PanelStrings.calculatorRowAccessibilityLabel(status: "ok", title: "4", expression: "2+2"),
            "Calculator result: 4, expression 2+2"
        )
        XCTAssertEqual(
            PanelStrings.calculatorRowAccessibilityLabel(status: "error", title: "Division by zero", expression: "1/0"),
            "Calculator error: Division by zero"
        )

        let hints = FlowBarModel.hints(for: .results)
        XCTAssertEqual(hints.map(\.keyGlyph), ["↑↓", "↵", "Esc"])
        XCTAssertEqual(hints.map(\.label), ["Navigate", "Open", "Close"])
        XCTAssertEqual(
            hints.map(\.accessibilityLabel),
            ["Navigate, Up Arrow Down Arrow", "Open, Return", "Close, Escape"]
        )
        XCTAssertEqual(FlowBarModel.hints(for: .emptyQuery).map(\.isEnabled), [true, false, true])
        XCTAssertEqual(FlowBarModel.hints(for: .noResults).map(\.isEnabled), [true, false, true])
    }
}
