@testable import HotwireNative
import WebKit
import XCTest

@MainActor
final class VisitableViewScrollPositionTests: XCTestCase {
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    private let webView = WKWebView()
    private var root: VisitableViewController!
    private var navigationController: UINavigationController!
    private var expandedBarHeight: CGFloat = 0

    override func setUp() {
        root = VisitableViewController(url: URL(string: "https://example.com")!)
        navigationController = UINavigationController(rootViewController: root)
        navigationController.navigationBar.prefersLargeTitles = true

        window.rootViewController = navigationController
        window.makeKeyAndVisible()

        webView.translatesAutoresizingMaskIntoConstraints = false
        root.activateVisitableWebView(webView)
        webView.scrollView.contentSize = CGSize(width: 390, height: 2000)
        window.layoutIfNeeded()

        expandedBarHeight = navigationController.navigationBar.frame.height
    }

    override func tearDown() {
        window.isHidden = true
        window.rootViewController = nil
    }

    func test_prepareScrollPosition_showsTheLargeTitleOfAScreenPushedFromAScrolledOne() {
        let scrollView = webView.scrollView
        scrollView.contentOffset.y = 300
        XCTAssertLessThan(navigationController.navigationBar.frame.height, expandedBarHeight)

        let pushed = VisitableViewController(url: URL(string: "https://example.com/pushed")!)
        root.deactivateVisitableWebView()
        pushed.activateVisitableWebView(webView)
        pushed.prepareVisitableScrollPosition(restoring: false)
        navigationController.pushViewController(pushed, animated: false)
        window.layoutIfNeeded()

        XCTAssertEqual(navigationController.navigationBar.frame.height, expandedBarHeight)
        XCTAssertEqual(scrollView.contentOffset.y, -scrollView.adjustedContentInset.top)
    }

    func test_prepareScrollPosition_showsTheLargeTitleOfAScreenRestoredAtTheTop() {
        let scrollView = webView.scrollView

        root.deactivateVisitableWebView()
        scrollView.contentOffset.y = 300
        root.activateVisitableWebView(webView)
        root.prepareVisitableScrollPosition(restoring: true)
        window.layoutIfNeeded()

        XCTAssertEqual(navigationController.navigationBar.frame.height, expandedBarHeight)
        XCTAssertEqual(scrollView.contentOffset.y, -scrollView.adjustedContentInset.top)
    }

    func test_prepareScrollPosition_leavesAScreenRestoredToAScrolledPositionAlone() {
        let scrollView = webView.scrollView
        scrollView.contentOffset.y = 300

        root.deactivateVisitableWebView()
        root.activateVisitableWebView(webView)
        window.layoutIfNeeded()
        let offset = scrollView.contentOffset

        root.prepareVisitableScrollPosition(restoring: true)
        window.layoutIfNeeded()

        XCTAssertEqual(scrollView.contentOffset, offset)
        XCTAssertLessThan(navigationController.navigationBar.frame.height, expandedBarHeight)
    }
}
