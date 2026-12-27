@testable import HotwireNative
import WebKit
import XCTest

@MainActor
final class VisitableViewLargeTitleTests: XCTestCase {
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    private let webView = WKWebView()
    private var root: VisitableViewController!
    private var navigationController: UINavigationController!
    private var expandedBarHeight: CGFloat = 0

    private var scrollView: UIScrollView { webView.scrollView }
    private var barHeight: CGFloat { navigationController.navigationBar.frame.height }

    override func setUp() {
        root = VisitableViewController(url: URL(string: "https://example.com")!)
        navigationController = UINavigationController(rootViewController: root)
        navigationController.navigationBar.prefersLargeTitles = true

        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        webView.translatesAutoresizingMaskIntoConstraints = false
        root.activateVisitableWebView(webView)
        scrollView.contentSize = CGSize(width: 390, height: 2000)
        window.layoutIfNeeded()

        expandedBarHeight = barHeight
    }

    override func tearDown() {
        window.isHidden = true
        window.rootViewController = nil
    }

    // MARK: A screen the web view moves to

    func test_activate_showsTheLargeTitleOfAScreenPushedFromAScrolledOne() {
        scrollView.contentOffset.y = 300
        XCTAssertLessThan(barHeight, expandedBarHeight)

        let pushed = VisitableViewController(url: URL(string: "https://example.com/pushed")!)
        root.deactivateVisitableWebView()
        pushed.activateVisitableWebView(webView)
        navigationController.pushViewController(pushed, animated: false)
        window.layoutIfNeeded()

        XCTAssertEqual(barHeight, expandedBarHeight)
        XCTAssertEqual(scrollView.contentOffset.y, -scrollView.adjustedContentInset.top)
    }

    func test_activate_showsTheLargeTitleOfAScreenThatWasAtTheTopWhenTheWebViewLeft() {
        root.deactivateVisitableWebView()
        scrollView.contentOffset.y = 300

        root.activateVisitableWebView(webView)
        window.layoutIfNeeded()

        XCTAssertEqual(barHeight, expandedBarHeight)
        XCTAssertEqual(scrollView.contentOffset.y, -scrollView.adjustedContentInset.top)
    }

    // Turbo restores the scroll position of such a screen.
    func test_activate_leavesAScreenThatWasScrolledWhenTheWebViewLeftAlone() {
        scrollView.contentOffset.y = 300
        window.layoutIfNeeded()
        let offset = scrollView.contentOffset
        root.deactivateVisitableWebView()

        root.activateVisitableWebView(webView)
        window.layoutIfNeeded()

        XCTAssertEqual(scrollView.contentOffset, offset)
        XCTAssertLessThan(barHeight, expandedBarHeight)
    }

    // MARK: A scrolled screen whose page rendered at the top

    func test_restoreScrollPosition_scrollsBackToWhereTheScreenWasWhenTheWebViewLeft() {
        scrollView.contentOffset.y = 300
        window.layoutIfNeeded()
        let offset = scrollView.contentOffset
        root.deactivateVisitableWebView()
        root.activateVisitableWebView(webView)
        scrollView.contentOffset.y = -scrollView.adjustedContentInset.top

        root.visitableView.restoreScrollPosition()

        XCTAssertEqual(scrollView.contentOffset, offset)
    }

    func test_restoreScrollPosition_stopsAtTheEndOfAPageThatGotShorter() {
        scrollView.contentOffset.y = 900
        window.layoutIfNeeded()
        root.deactivateVisitableWebView()
        root.activateVisitableWebView(webView)
        scrollView.contentSize.height = 1000
        scrollView.contentOffset.y = -scrollView.adjustedContentInset.top

        root.visitableView.restoreScrollPosition()

        let end = 1000 + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
        XCTAssertEqual(scrollView.contentOffset.y, end)
    }

    func test_restoreScrollPosition_leavesAPageThatTurboScrolledAlone() {
        scrollView.contentOffset.y = 300
        window.layoutIfNeeded()
        root.deactivateVisitableWebView()
        root.activateVisitableWebView(webView)
        scrollView.contentOffset.y = 120

        root.visitableView.restoreScrollPosition()

        XCTAssertEqual(scrollView.contentOffset.y, 120)
    }

    func test_restoreScrollPosition_leavesAScreenThatWasAtTheTopAlone() {
        root.deactivateVisitableWebView()
        root.activateVisitableWebView(webView)
        window.layoutIfNeeded()
        let offset = scrollView.contentOffset

        root.visitableView.restoreScrollPosition()

        XCTAssertEqual(scrollView.contentOffset, offset)
    }

    // MARK: A title that collapsed while the page loaded

    func test_expandLargeTitleAtTopOfContent_expandsALargeTitleThatCollapsedAtTheTopOfThePage() {
        let expandedTopInset = scrollView.adjustedContentInset.top
        collapseLargeTitleWithTransientScroll()
        XCTAssertLessThan(barHeight, expandedBarHeight)

        root.visitableView.expandLargeTitleAtTopOfContent()
        window.layoutIfNeeded()

        XCTAssertEqual(barHeight, expandedBarHeight)
        XCTAssertEqual(scrollView.adjustedContentInset.top, expandedTopInset)
        XCTAssertEqual(scrollView.contentOffset.y, -expandedTopInset)
    }

    func test_expandLargeTitleAtTopOfContent_leavesAScrolledPageAlone() {
        scrollView.contentOffset.y = 300
        window.layoutIfNeeded()
        let offset = scrollView.contentOffset
        let collapsedBarHeight = barHeight

        root.visitableView.expandLargeTitleAtTopOfContent()
        window.layoutIfNeeded()

        XCTAssertEqual(scrollView.contentOffset, offset)
        XCTAssertEqual(barHeight, collapsedBarHeight)
    }

    func test_expandLargeTitleAtTopOfContent_leavesAnExpandedLargeTitleAsItIs() {
        let offset = scrollView.contentOffset

        root.visitableView.expandLargeTitleAtTopOfContent()
        window.layoutIfNeeded()

        XCTAssertEqual(scrollView.contentOffset, offset)
        XCTAssertEqual(barHeight, expandedBarHeight)
    }

    /// Mimics what a zoom scale change does on a page's first paint: the content
    /// offset jumps into the page and then returns to the top.
    private func collapseLargeTitleWithTransientScroll() {
        scrollView.contentOffset.y = 100
        scrollView.contentOffset.y = -scrollView.adjustedContentInset.top
    }
}
