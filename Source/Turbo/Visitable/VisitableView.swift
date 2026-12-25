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
    }

    open func deactivateWebView() {
        if let scrollView = webView?.scrollView {
            wasScrolledWhenDeactivated = scrollView.contentOffset.y > -scrollView.adjustedContentInset.top
        }
        isSettlingAtTopOfContent = false

        removeRefreshControl()
        webView?.removeFromSuperview()
        webView = nil
        visitable = nil
    }

    private func showOrHideWebView() {
        webView?.isHidden = isShowingScreenshot
    }

    // MARK: Scroll Position

    private var wasScrolledWhenDeactivated = false
    private var isSettlingAtTopOfContent = false

    /// Positions the web view for a visit that just moved it to this view.
    ///
    /// The web view arrives at the offset the previous screen left it at, and
    /// the navigation bar takes that for a scrolled page: a large title lays
    /// out collapsed and stays that way once the page renders at the top. So
    /// the web view starts at the top of its content instead. A screen that is
    /// restored to a scrolled position is left as it is.
    func prepareScrollPosition(restoring: Bool) {
        guard !(restoring && wasScrolledWhenDeactivated), let scrollView = webView?.scrollView else { return }

        // The top inset of this screen is only known once it is laid out, so go
        // far enough above the top for any large title to expand, and settle
        // at the top in the next layout.
        var offset = scrollView.contentOffset
        offset.y = -scrollView.adjustedContentInset.top - scrollView.bounds.height
        scrollView.setContentOffset(offset, animated: false)

        isSettlingAtTopOfContent = true
        setNeedsLayout()
    }

    private func settleAtTopOfContent() {
        guard isSettlingAtTopOfContent, window != nil, let scrollView = webView?.scrollView else { return }

        isSettlingAtTopOfContent = false

        let top = -scrollView.adjustedContentInset.top
        if scrollView.contentOffset.y < top {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: top), animated: false)
        }
    }

    // MARK: Large Title

    /// The largest top safe area inset seen at the current size, which is the
    /// inset while the navigation bar shows its large title.
    private var expandedTopSafeAreaInset: CGFloat = 0
    private var expandedTopSafeAreaInsetSize: CGSize = .zero

    override open func layoutSubviews() {
        super.layoutSubviews()
        updateExpandedTopSafeAreaInset()
        settleAtTopOfContent()
    }

    override open func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        updateExpandedTopSafeAreaInset()
    }

    private func updateExpandedTopSafeAreaInset() {
        if bounds.size != expandedTopSafeAreaInsetSize {
            expandedTopSafeAreaInsetSize = bounds.size
            expandedTopSafeAreaInset = safeAreaInsets.top
        } else {
            expandedTopSafeAreaInset = max(expandedTopSafeAreaInset, safeAreaInsets.top)
        }
    }

    /// Expands the navigation bar's large title again if it collapsed while the
    /// page was loading and the web view is still scrolled to the top.
    ///
    /// The first paint of a page can change the web view's zoom scale, which
    /// moves the content offset for a moment. The navigation bar follows that
    /// offset and collapses, and UIKit doesn't expand it again on its own.
    func expandCollapsedLargeTitle() {
        guard let scrollView = webView?.scrollView,
              !scrollView.isTracking, !scrollView.isDragging, !scrollView.isDecelerating else { return }

        let collapsedBy = expandedTopSafeAreaInset - safeAreaInsets.top
        let offset = scrollView.contentOffset
        let isScrolledToTop = abs(offset.y + scrollView.adjustedContentInset.top) < 1
        guard collapsedBy > 0, isScrolledToTop else { return }

        scrollView.setContentOffset(CGPoint(x: offset.x, y: offset.y - collapsedBy), animated: false)

        // The scroll view shifts its offset again when the expanded bar grows the
        // safe area, so settle it back at the top.
        let top = -scrollView.adjustedContentInset.top
        if scrollView.contentOffset.y < top {
            scrollView.setContentOffset(CGPoint(x: offset.x, y: top), animated: false)
        }
    }

    // MARK: Refresh Control

    open lazy var refreshControl: UIRefreshControl = {
        let refreshControl = UIRefreshControl()
        refreshControl.translatesAutoresizingMaskIntoConstraints = false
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
        scrollView.addSubview(refreshControl)

        /// Infer refresh control's default height from its frame, if given.
        /// Otherwise fallback to 60 (the default height).
        let refreshControlHeight = refreshControl.frame.height > 0 ? refreshControl.frame.height : 60

        NSLayoutConstraint.activate([
            refreshControl.centerXAnchor.constraint(equalTo: centerXAnchor),
            refreshControl.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor),
            refreshControl.heightAnchor.constraint(equalToConstant: refreshControlHeight)
        ])
        #endif
    }

    private func removeRefreshControl() {
        refreshControl.endRefreshing()
        refreshControl.removeFromSuperview()
    }

    @objc func refresh(_ sender: AnyObject) {
        visitable?.visitableViewDidRequestRefresh()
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
