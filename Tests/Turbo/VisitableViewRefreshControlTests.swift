@testable import HotwireNative
import WebKit
import XCTest

@MainActor
final class VisitableViewRefreshControlTests: XCTestCase {
    private let webView = WKWebView()
    private let visitable = VisitableViewController(url: URL(string: "https://example.com")!)
    private let delegate = RefreshRequestSpy()
    private let refreshControl = RefreshControlSpy()

    override func setUp() {
        webView.translatesAutoresizingMaskIntoConstraints = false
        visitable.visitableDelegate = delegate
        visitable.visitableView.refreshControl = refreshControl
    }

    private func layOut(width: CGFloat, height: CGFloat) {
        visitable.view.frame = CGRect(x: 0, y: 0, width: width, height: height)
        visitable.view.layoutIfNeeded()
    }

    // UIKit then places the control: in a navigation bar with large titles, or at
    // the top of the scroll view.
    func test_activate_makesTheRefreshControlTheOneOfTheScrollView() {
        visitable.activateVisitableWebView(webView)

        XCTAssertTrue(webView.scrollView.refreshControl === refreshControl)
        XCTAssertTrue(refreshControl.constraints.isEmpty)
    }

    func test_deactivate_takesTheRefreshControlOffTheScrollView() {
        visitable.activateVisitableWebView(webView)

        visitable.deactivateVisitableWebView()

        XCTAssertNil(webView.scrollView.refreshControl)
        XCTAssertNil(refreshControl.superview)
    }

    func test_turningPullToRefreshOff_takesTheRefreshControlOffTheScrollView() {
        visitable.activateVisitableWebView(webView)

        visitable.visitableView.allowsPullToRefresh = false

        XCTAssertNil(webView.scrollView.refreshControl)
    }

    // UIKit takes the distance a pull has to go from the height the scroll view
    // has when the refresh control is added, which is zero before the first layout.
    func test_layout_addsTheRefreshControlAgainOnceTheWebViewHasItsSize() {
        visitable.activateVisitableWebView(webView)
        XCTAssertEqual(webView.scrollView.bounds.height, 0)
        refreshControl.addedToSuperviewCalls = 0

        layOut(width: 400, height: 800)

        XCTAssertEqual(webView.scrollView.bounds.height, 800)
        XCTAssertEqual(refreshControl.addedToSuperviewCalls, 1)
        XCTAssertNotNil(refreshControl.superview)
    }

    func test_layout_leavesTheRefreshControlWhenTheWebViewKeepsItsSize() {
        visitable.activateVisitableWebView(webView)
        layOut(width: 400, height: 800)
        refreshControl.addedToSuperviewCalls = 0

        visitable.visitableView.setNeedsLayout()
        layOut(width: 400, height: 800)

        XCTAssertEqual(refreshControl.addedToSuperviewCalls, 0)
    }

    func test_layout_addsTheRefreshControlAgainWhenTheWebViewChangesHeight() {
        visitable.activateVisitableWebView(webView)
        layOut(width: 400, height: 800)
        refreshControl.addedToSuperviewCalls = 0

        layOut(width: 800, height: 400)

        XCTAssertEqual(refreshControl.addedToSuperviewCalls, 1)
    }

    func test_layout_doesNotAddTheRefreshControlWhenPullToRefreshIsOff() {
        visitable.visitableView.allowsPullToRefresh = false
        visitable.activateVisitableWebView(webView)

        layOut(width: 400, height: 800)

        XCTAssertNil(refreshControl.superview)
    }

    func test_refresh_requestsARefreshOfTheScreenTheWebViewIsOn() {
        visitable.activateVisitableWebView(webView)

        visitable.visitableView.refresh(refreshControl)

        XCTAssertEqual(delegate.refreshRequests, 1)
        XCTAssertEqual(refreshControl.endRefreshingCalls, 0)
    }

    // UIKit can leave the control following the web view's scroll view, so a
    // pull on the next screen starts it refreshing as well.
    func test_refresh_endsTheRefreshOfAScreenTheWebViewHasLeft() {
        visitable.activateVisitableWebView(webView)
        visitable.deactivateVisitableWebView()
        refreshControl.endRefreshingCalls = 0

        visitable.visitableView.refresh(refreshControl)

        XCTAssertEqual(refreshControl.endRefreshingCalls, 1)
        XCTAssertEqual(delegate.refreshRequests, 0)
    }

    func test_refresh_endsTheRefreshOfAScreenThatNoLongerAllowsPullToRefresh() {
        visitable.activateVisitableWebView(webView)
        visitable.visitableView.allowsPullToRefresh = false
        refreshControl.endRefreshingCalls = 0

        visitable.visitableView.refresh(refreshControl)

        XCTAssertEqual(refreshControl.endRefreshingCalls, 1)
        XCTAssertEqual(delegate.refreshRequests, 0)
    }

    func test_refresh_endsTheRefreshOfAControlThatIsNoLongerTheOneOfTheScrollView() {
        visitable.activateVisitableWebView(webView)
        webView.scrollView.refreshControl = UIRefreshControl()
        refreshControl.endRefreshingCalls = 0

        visitable.visitableView.refresh(refreshControl)

        XCTAssertEqual(refreshControl.endRefreshingCalls, 1)
        XCTAssertEqual(delegate.refreshRequests, 0)
    }

    func test_didRefresh_endsTheRefreshWhenTheWebViewIsNotBeingPulled() {
        visitable.activateVisitableWebView(webView)
        refreshControl.endRefreshingCalls = 0

        visitable.visitableDidRefresh()

        XCTAssertEqual(refreshControl.endRefreshingCalls, 1)
    }
}

private final class RefreshControlSpy: UIRefreshControl {
    var endRefreshingCalls = 0
    var addedToSuperviewCalls = 0

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if superview != nil {
            addedToSuperviewCalls += 1
        }
    }

    override func endRefreshing() {
        endRefreshingCalls += 1
        super.endRefreshing()
    }
}

private final class RefreshRequestSpy: VisitableDelegate {
    var refreshRequests = 0

    func visitableViewWillAppear(_ visitable: Visitable) {}
    func visitableViewDidAppear(_ visitable: Visitable) {}
    func visitableViewWillDisappear(_ visitable: Visitable) {}
    func visitableViewDidDisappear(_ visitable: Visitable) {}
    func visitableDidRequestReload(_ visitable: Visitable) {}

    func visitableDidRequestRefresh(_ visitable: Visitable) {
        refreshRequests += 1
    }
}
