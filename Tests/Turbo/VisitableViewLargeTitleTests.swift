@testable import HotwireNative
import WebKit
import XCTest

@MainActor
final class VisitableViewLargeTitleTests: XCTestCase {
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    private let webView = WKWebView()
    private var visitable: VisitableViewController!
    private var navigationController: UINavigationController!

    override func setUp() {
        visitable = VisitableViewController(url: URL(string: "https://example.com")!)
        navigationController = UINavigationController(rootViewController: visitable)
        navigationController.navigationBar.prefersLargeTitles = true

        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        webView.translatesAutoresizingMaskIntoConstraints = false
        visitable.activateVisitableWebView(webView)
        webView.scrollView.contentSize = CGSize(width: 390, height: 2000)
        window.layoutIfNeeded()
    }

    override func tearDown() {
        window.isHidden = true
        window.rootViewController = nil
    }

    func test_expandCollapsedLargeTitle_expandsALargeTitleThatCollapsedAtTheTopOfThePage() {
        let scrollView = webView.scrollView
        let expandedBarHeight = navigationController.navigationBar.frame.height
        let expandedTopInset = scrollView.adjustedContentInset.top

        collapseLargeTitleWithTransientScroll()
        XCTAssertLessThan(navigationController.navigationBar.frame.height, expandedBarHeight)

        visitable.expandVisitableCollapsedLargeTitle()

        XCTAssertEqual(navigationController.navigationBar.frame.height, expandedBarHeight)
        XCTAssertEqual(scrollView.adjustedContentInset.top, expandedTopInset)
        XCTAssertEqual(scrollView.contentOffset.y, -expandedTopInset)
    }

    func test_expandCollapsedLargeTitle_leavesAScrolledPageAlone() {
        let scrollView = webView.scrollView

        scrollView.contentOffset.y = 300
        let offset = scrollView.contentOffset
        let collapsedBarHeight = navigationController.navigationBar.frame.height

        visitable.expandVisitableCollapsedLargeTitle()

        XCTAssertEqual(scrollView.contentOffset, offset)
        XCTAssertEqual(navigationController.navigationBar.frame.height, collapsedBarHeight)
    }

    func test_expandCollapsedLargeTitle_leavesAnExpandedLargeTitleAlone() {
        let scrollView = webView.scrollView
        let offset = scrollView.contentOffset
        let barHeight = navigationController.navigationBar.frame.height

        visitable.expandVisitableCollapsedLargeTitle()

        XCTAssertEqual(scrollView.contentOffset, offset)
        XCTAssertEqual(navigationController.navigationBar.frame.height, barHeight)
    }

    /// Mimics what a zoom scale change does on a page's first paint: the content
    /// offset jumps into the page and then returns to the top.
    private func collapseLargeTitleWithTransientScroll() {
        let scrollView = webView.scrollView
        scrollView.contentOffset.y = 100
        scrollView.contentOffset.y = -scrollView.adjustedContentInset.top
    }
}
