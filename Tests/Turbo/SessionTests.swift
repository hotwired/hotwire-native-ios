import Embassy
@testable import HotwireNative
import WebKit
import XCTest

private let defaultTimeout: TimeInterval = 10000
private let turboTimeout: TimeInterval = 30

class SessionTests: XCTestCase {
    private let sessionDelegate = TestSessionDelegate()
    private var session: Session!
    private var eventLoop: SelectorEventLoop!
    private var server: DefaultHTTPServer!

    @MainActor
    override func setUp() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.applicationNameForUserAgent = "Hotwire Native iOS Test/1.0"

        session = Session(webViewConfiguration: configuration)
        session.delegate = sessionDelegate

        eventLoop = try SelectorEventLoop(selector: KqueueSelector())
        server = DefaultHTTPServer.turboServer(eventLoop: eventLoop)
        try server.start()
        DispatchQueue.global().async { self.eventLoop.runForever() }
    }

    override func tearDown() {
        session.webView.configuration.userContentController.removeScriptMessageHandler(forName: "turbo")

        server.stopAndWait()
        eventLoop.stop()
    }

    func test_init_initializesWebViewWithConfiguration() {
        XCTAssertEqual(session.webView.configuration.applicationNameForUserAgent, "Hotwire Native iOS Test/1.0")
    }

    func test_coldBootVisit_makesTheSessionTheVisitableDelegate() {
        let visitable = TestVisitable(url: url("/"))
        XCTAssertNil(visitable.visitableDelegate)

        session.visit(visitable)
        XCTAssertIdentical(visitable.visitableDelegate, session)
    }

    func test_coldBootVisit_callsStartRequest() {
        let visitable = TestVisitable(url: url("/"))
        session.visit(visitable)

        XCTAssertTrue(sessionDelegate.sessionDidStartRequestCalled)
    }

    func test_coldBootVisit_whenVisitSucceeds_callsSessionDidLoadWebViewDelegateMethod() async {
        await visit("/")

        XCTAssertTrue(sessionDelegate.sessionDidLoadWebViewCalled)
        XCTAssertFalse(sessionDelegate.sessionDidFailRequestCalled)
    }

    func test_coldBootVisit_whenVisitSucceeds_callsSessionDidFinishRequestDelegateMethod() async {
        await visit("/")

        XCTAssertTrue(sessionDelegate.sessionDidFinishRequestCalled)
        XCTAssertFalse(sessionDelegate.sessionDidFailRequestCalled)
    }

    func test_coldBootVisit_whenVisitSucceeds_configuresJavaScriptBridge() async throws {
        await visit("/")

        XCTAssertTrue(sessionDelegate.sessionDidLoadWebViewCalled)
        let result = try await session.webView.evaluateJavaScript("Turbo.navigator.adapter == window.turboNative")
        XCTAssertTrue(try XCTUnwrap(result as? Bool))
    }

    func test_coldBootVisit_whenVisitFailsFromHTTPError_callsSessionDidFailRequestDelegateMethod() async {
        await visit("/invalid")

        XCTAssertTrue(sessionDelegate.sessionDidFailRequestCalled)
    }

    func test_coldBootVisit_whenVisitFailsFromHTTPError_providesAnError() async throws {
        await visit("/invalid")

        XCTAssertNotNil(sessionDelegate.failedRequestError)
        let error = try XCTUnwrap(sessionDelegate.failedRequestError)
        XCTAssertEqual(error, .http(.client(.notFound)))
    }

    func test_coldBootVisit_whenVisitFailsFromHTTPError_callsSessionDidFinishRequestDelegateMethod() async {
        await visit("/invalid")

        XCTAssertTrue(sessionDelegate.sessionDidFinishRequestCalled)
    }

    @MainActor
    func test_coldBootVisit_whenVisitFailsFromMissingLibrary_providesNotReadyAndNotPresentErrors() async throws {
        let expectation = self.expectation(description: "Wait for both load errors.")
        expectation.expectedFulfillmentCount = 2
        sessionDelegate.didChange = { expectation.fulfill() }

        let visitable = TestVisitable(url: url("/missing-library"))
        session.visit(visitable)
        await fulfillment(of: [expectation], timeout: turboTimeout + defaultTimeout)

        XCTAssertTrue(sessionDelegate.sessionDidFailRequestCalled)
        XCTAssertEqual(sessionDelegate.allFailedRequestErrors.count, 2)
        XCTAssertEqual(sessionDelegate.allFailedRequestErrors[0], .load(.notReady))
        XCTAssertEqual(sessionDelegate.allFailedRequestErrors[1], .load(.notPresent))
    }

    @MainActor
    func test_coldBootVisit_whenRedirectedToAnotherOrigin_proposesTheVisitWithoutFailing() async throws {
        let visitable = TestVisitable(url: url("/cross-origin-redirect"))
        try await waitForProposedVisit { session.visit(visitable) }

        XCTAssertEqual(sessionDelegate.proposedVisitLocation, URL(string: "http://127.0.0.1:8080/"))
        XCTAssertTrue(sessionDelegate.sessionDidFinishRequestCalled)
        XCTAssertFalse(sessionDelegate.sessionDidFailRequestCalled)
        XCTAssertFalse(visitable.visitableView.activityIndicatorView.isAnimating)
    }

    @MainActor
    func test_refresh_whenRedirectedToAnotherOrigin_endsWithoutFailing() async throws {
        let visitable = TestVisitable(url: url("/cross-origin-redirect"))
        // The refresh control only starts refreshing inside a window.
        let window = UIWindow(frame: UIScreen.main.bounds)
        visitable.visitableView.frame = window.bounds
        window.addSubview(visitable.visitableView)
        window.isHidden = false

        try await waitForProposedVisit { session.visit(visitable) }
        session.visitableViewDidAppear(visitable)
        sessionDelegate.sessionDidFailRequestCalled = false

        try await waitForProposedVisit {
            session.visitableDidRequestRefresh(visitable)
            XCTAssertTrue(visitable.visitableView.isRefreshing)
        }

        XCTAssertFalse(sessionDelegate.sessionDidFailRequestCalled)
        XCTAssertFalse(visitable.visitableView.isRefreshing)
    }

    // MARK: - Server

    @MainActor
    private func visit(_ path: String, timeout: TimeInterval = defaultTimeout) async {
        let expectation = self.expectation(description: "Wait for request to load.")
        sessionDelegate.didChange = { expectation.fulfill() }

        let visitable = TestVisitable(url: url(path))
        session.visit(visitable)
        await fulfillment(of: [expectation], timeout: timeout)
    }

    /// Waits for a proposed visit, and long enough for WebKit to report the canceled navigation.
    @MainActor
    private func waitForProposedVisit(after action: () -> Void) async throws {
        let expectation = self.expectation(description: "Wait for a visit to be proposed.")
        expectation.assertForOverFulfill = false
        sessionDelegate.didChange = { expectation.fulfill() }
        action()
        await fulfillment(of: [expectation], timeout: defaultTimeout)

        sessionDelegate.didChange = nil
        try await Task.sleep(nanoseconds: 500_000_000)
    }

    private func url(_ path: String) -> URL {
        let baseURL = URL(string: "http://localhost:8080")!
        let relativePath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return baseURL.appendingPathComponent(relativePath)
    }
}
