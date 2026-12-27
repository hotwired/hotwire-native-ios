import UIKit
import WebKit

open class VisitableView: UIView {
    override public init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    public required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        setup()
    }

    private func setup() {
        installActivityIndicatorView()
    }

    // MARK: Web View

    open var webView: WKWebView?
    private weak var visitable: Visitable?

    open func activateWebView(_ webView: WKWebView, forVisitable visitable: Visitable) {
        self.webView = webView
        self.visitable = visitable
        // iOS 14 fallback: with no explicit contentScrollView, UIKit's heuristic requires
        // the scrollable view to be the first subview for large-title / tab-bar-minimize
        // to work. On iOS 15+ this is made robust by setContentScrollView in Visitable.
        insertSubview(webView, at: 0)
        addFillConstraints(for: webView)
        installRefreshControl()
        showOrHideWebView()

        if scrolledDistanceWhenDeactivated == nil {
            revealTopOfContent()
        }
    }

    open func deactivateWebView() {
        if let scrollView = webView?.scrollView {
            let distance = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
            scrolledDistanceWhenDeactivated = distance > 0 ? distance : nil
        }
        isRevealingTopOfContent = false

        removeRefreshControl()
        webView?.removeFromSuperview()
        webView = nil
        visitable = nil
    }

    private func showOrHideWebView() {
        webView?.isHidden = isShowingScreenshot
    }

    override open func layoutSubviews() {
        super.layoutSubviews()
        reinstallRefreshControlIfScrollViewResized()
        layOutWebViewKeepingPulledContentOffset()
        settleAtTopOfContent()
    }

    // MARK: Large Title

    /// How far below its top the page was scrolled, if it was.
    private var scrolledDistanceWhenDeactivated: CGFloat?
    private var isRevealingTopOfContent = false

    /// Scrolls the web view to the top of its content, in a way that makes a
    /// navigation bar show its large title.
    ///
    /// The navigation bar collapses a large title when the scroll view is
    /// scrolled, and doesn't expand it again when the offset is set back to
    /// the top. It does when the scroll view is pulled down, so the offset
    /// goes far above the top, and settles at the top in the layout that
    /// follows, once the top inset of the expanded bar is known.
    private func revealTopOfContent() {
        guard let scrollView = webView?.scrollView else { return }

        var offset = scrollView.contentOffset
        offset.y = -scrollView.adjustedContentInset.top - scrollView.bounds.height
        scrollView.setContentOffset(offset, animated: false)

        isRevealingTopOfContent = true
        setNeedsLayout()

        // On screen, settle before the next frame.
        window?.layoutIfNeeded()
    }

    private func settleAtTopOfContent() {
        guard isRevealingTopOfContent, window != nil, let scrollView = webView?.scrollView else { return }

        isRevealingTopOfContent = false

        let top = -scrollView.adjustedContentInset.top
        if scrollView.contentOffset.y < top {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: top), animated: false)
        }
    }

    /// Shows the large title again when it collapsed while the page was loading.
    ///
    /// The first paint of a page can change the web view's zoom scale, which
    /// moves the content offset for a moment. The navigation bar follows that
    /// offset and collapses its large title.
    func expandLargeTitleAtTopOfContent() {
        guard let scrollView = webView?.scrollView,
              !scrollView.isTracking, !scrollView.isDecelerating,
              abs(scrollView.contentOffset.y + scrollView.adjustedContentInset.top) < 1 else { return }

        revealTopOfContent()
    }

    /// Puts a page that rendered at the top back at the scroll position its
    /// screen had when the web view left it.
    ///
    /// Turbo restores that position itself as long as it remembers it. It
    /// forgets it when the web view reloads on another screen, for example
    /// after a pull to refresh there.
    func restoreScrollPosition() {
        guard let scrollView = webView?.scrollView,
              let distance = scrolledDistanceWhenDeactivated,
              !scrollView.isTracking, !scrollView.isDecelerating else { return }

        let inset = scrollView.adjustedContentInset
        guard abs(scrollView.contentOffset.y + inset.top) < 1 else { return }

        let bottom = scrollView.contentSize.height + inset.bottom - scrollView.bounds.height
        let y = max(-inset.top, min(distance - inset.top, bottom))
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: y), animated: false)
    }

    /// Lays out the web view, and puts its scroll position back when that
    /// moved it while the user is pulling.
    ///
    /// A refresh that starts makes a navigation bar with large titles taller.
    /// The web view then sets the frame of its scroll view again, and UIKit
    /// moves a scroll view that is pulled past its edge back to that edge: the
    /// page jumps under the finger.
    private func layOutWebViewKeepingPulledContentOffset() {
        guard let webView, webView.scrollView.isTracking else { return }

        let scrollView = webView.scrollView
        let contentOffset = scrollView.contentOffset
        let size = scrollView.bounds.size
        webView.layoutIfNeeded()

        if scrollView.bounds.size == size, scrollView.contentOffset != contentOffset {
            scrollView.contentOffset = contentOffset
        }
    }

    // MARK: Refresh Control

    open lazy var refreshControl: UIRefreshControl = {
        let refreshControl = UIRefreshControl()
        refreshControl.addTarget(self, action: #selector(refresh(_:)), for: .valueChanged)
        return refreshControl
    }()

    open var allowsPullToRefresh: Bool = true {
        didSet {
            if allowsPullToRefresh {
                installRefreshControl()
            } else {
                removeRefreshControl()
            }
        }
    }

    open var isRefreshing: Bool {
        refreshControl.isRefreshing
    }

    private func installRefreshControl() {
        guard let scrollView = webView?.scrollView, allowsPullToRefresh else { return }

        #if !targetEnvironment(macCatalyst)
        // UIKit places the control: in the navigation bar when that shows large
        // titles, at the top of the scroll view otherwise.
        scrollView.refreshControl = refreshControl
        refreshControlScrollViewHeight = scrollView.bounds.height
        #endif
    }

    /// The height of the web view's scroll view when the refresh control was
    /// added to it.
    private var refreshControlScrollViewHeight: CGFloat?

    /// Adds the refresh control again when the web view's scroll view has
    /// changed height since.
    ///
    /// UIKit works out how far a pull has to go to start a refresh when the
    /// control is added, from the height of the scroll view, and doesn't update
    /// it while a navigation bar with large titles hosts the control. A control
    /// added before the web view is laid out keeps a distance of zero: it
    /// refreshes after a few points, again and again during one pull.
    private func reinstallRefreshControlIfScrollViewResized() {
        guard let scrollView = webView?.scrollView, scrollView.refreshControl === refreshControl,
              scrollView.bounds.height != refreshControlScrollViewHeight,
              !refreshControl.isRefreshing, !scrollView.isTracking else { return }

        scrollView.refreshControl = nil
        installRefreshControl()
    }

    private func removeRefreshControl() {
        stopEndingRefreshOnRelease()
        refreshControl.endRefreshing()
        if let scrollView = webView?.scrollView, scrollView.refreshControl === refreshControl {
            scrollView.refreshControl = nil
        }
        refreshControl.removeFromSuperview()
    }

    private var isEndingRefreshOnRelease = false

    /// Ends the refresh, once the user has let go of the web view.
    ///
    /// A refresh that ends during the pull that started it moves the page
    /// under the finger, and the rest of that pull can start another one.
    func finishRefreshing() {
        guard let scrollView = webView?.scrollView, scrollView.isTracking else {
            refreshControl.endRefreshing()
            return
        }

        guard !isEndingRefreshOnRelease else { return }

        isEndingRefreshOnRelease = true
        scrollView.panGestureRecognizer.addTarget(self, action: #selector(endRefreshingOnRelease(_:)))
    }

    @objc private func endRefreshingOnRelease(_ panGestureRecognizer: UIPanGestureRecognizer) {
        switch panGestureRecognizer.state {
        case .ended, .cancelled, .failed:
            stopEndingRefreshOnRelease()
            refreshControl.endRefreshing()
        default:
            break
        }
    }

    private func stopEndingRefreshOnRelease() {
        guard isEndingRefreshOnRelease else { return }

        isEndingRefreshOnRelease = false
        webView?.scrollView.panGestureRecognizer.removeTarget(self, action: #selector(endRefreshingOnRelease(_:)))
    }

    @objc func refresh(_ sender: AnyObject) {
        // UIKit can leave a refresh control following the web view's scroll view
        // after it was taken off it, so a pull on another screen starts this one
        // too. Nothing would end that refresh, and the spinner would still be
        // running when the web view comes back to this screen.
        guard let visitable, webView?.scrollView.refreshControl === refreshControl else {
            refreshControl.endRefreshing()
            return
        }

        visitable.visitableViewDidRequestRefresh()
    }

    // MARK: Activity Indicator

    open lazy var activityIndicatorView: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.color = UIColor.gray
        view.hidesWhenStopped = true
        return view
    }()

    private func installActivityIndicatorView() {
        addSubview(activityIndicatorView)
        NSLayoutConstraint.activate([
            activityIndicatorView.centerXAnchor.constraint(equalTo: centerXAnchor),
            activityIndicatorView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    open func showActivityIndicator() {
        guard !isRefreshing else { return }

        activityIndicatorView.startAnimating()
        bringSubviewToFront(activityIndicatorView)
    }

    open func hideActivityIndicator() {
        activityIndicatorView.stopAnimating()
    }

    // MARK: Screenshots

    private lazy var screenshotContainerView: UIView = {
        let view = UIView(frame: .zero)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.backgroundColor = self.backgroundColor
        return view
    }()

    private var screenshotView: UIView?

    var isShowingScreenshot: Bool {
        screenshotContainerView.superview != nil
    }

    open func updateScreenshot() {
        guard !isShowingScreenshot, let webView = webView, let screenshot = webView.snapshotView(afterScreenUpdates: false) else { return }

        screenshotView?.removeFromSuperview()
        screenshot.translatesAutoresizingMaskIntoConstraints = false
        screenshotContainerView.addSubview(screenshot)

        NSLayoutConstraint.activate([
            screenshot.centerXAnchor.constraint(equalTo: screenshotContainerView.centerXAnchor),
            screenshot.topAnchor.constraint(equalTo: screenshotContainerView.topAnchor),
            screenshot.widthAnchor.constraint(equalToConstant: screenshot.bounds.size.width),
            screenshot.heightAnchor.constraint(equalToConstant: screenshot.bounds.size.height)
        ])

        screenshotView = screenshot
    }

    open func showScreenshot() {
        guard !isShowingScreenshot, !isRefreshing else { return }

        addSubview(screenshotContainerView)
        addFillConstraints(for: screenshotContainerView)
        showOrHideWebView()
    }

    open func hideScreenshot() {
        screenshotContainerView.removeFromSuperview()
        showOrHideWebView()
    }

    open func clearScreenshot() {
        screenshotView?.removeFromSuperview()
    }

    // MARK: - Constraints

    private func addFillConstraints(for view: UIView) {
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor),
            view.trailingAnchor.constraint(equalTo: trailingAnchor),
            view.topAnchor.constraint(equalTo: topAnchor),
            view.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
}
