@testable import HotwireNative
import WebKit
import XCTest

@MainActor
final class VisitableViewPulledContentOffsetTests: XCTestCase {
    private let webView = WebViewStub()
    private let visitable = VisitableViewController(url: URL(string: "https://example.com")!)
    private let pulled = CGPoint(x: 0, y: -300)
    private let atRest = CGPoint(x: 0, y: -200)

    override func setUp() {
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.addSubview(webView.scrollViewStub)
        visitable.activateVisitableWebView(webView)
        visitable.view.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        visitable.view.layoutIfNeeded()
        webView.scrollViewStub.contentOffset = pulled
    }

    private func layOutAgain() {
        webView.setNeedsLayout()
        visitable.visitableView.setNeedsLayout()
        visitable.view.layoutIfNeeded()
    }

    // WKWebView sets the frame of its scroll view in every layout, and UIKit then
    // moves a scroll view that is pulled past its edge back to that edge.
    func test_layout_keepsTheContentOffsetWhenTheWebViewMovesItDuringAPull() {
        webView.scrollViewStub.isTrackingStub = true
        webView.contentOffsetSetByLayout = atRest

        layOutAgain()

        XCTAssertEqual(webView.layoutCalls, 1)
        XCTAssertEqual(webView.scrollViewStub.contentOffset, pulled)
    }

    func test_layout_leavesTheContentOffsetWhenTheWebViewIsNotBeingPulled() {
        webView.contentOffsetSetByLayout = atRest

        layOutAgain()

        XCTAssertEqual(webView.layoutCalls, 1)
        XCTAssertEqual(webView.scrollViewStub.contentOffset, atRest)
    }

    func test_layout_leavesTheContentOffsetWhenTheScrollViewChangesSizeDuringAPull() {
        webView.scrollViewStub.isTrackingStub = true
        webView.contentOffsetSetByLayout = atRest
        webView.sizeSetByLayout = CGSize(width: 400, height: 500)

        layOutAgain()

        XCTAssertEqual(webView.layoutCalls, 1)
        XCTAssertEqual(webView.scrollViewStub.contentOffset, atRest)
    }
}

private final class ScrollViewStub: UIScrollView {
    var isTrackingStub = false

    override var isTracking: Bool {
        isTrackingStub
    }
}

private final class WebViewStub: WKWebView {
    let scrollViewStub = ScrollViewStub()
    var contentOffsetSetByLayout: CGPoint?
    var sizeSetByLayout: CGSize?
    var layoutCalls = 0

    override var scrollView: UIScrollView {
        scrollViewStub
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let contentOffsetSetByLayout else { return }

        layoutCalls += 1
        if let sizeSetByLayout {
            scrollViewStub.bounds.size = sizeSetByLayout
        }
        scrollViewStub.contentOffset = contentOffsetSetByLayout
    }
}
