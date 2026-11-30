@testable import HotwireNative
import UIKit
import XCTest

final class HotwireNavigationControllerTests: XCTestCase {
    override func setUp() {
        navigationController = HotwireNavigationController()
        viewControllers = (1...3).map { VisitableViewController(url: baseURL.appendingPathComponent("\($0)")) }
        navigationController.setViewControllers(viewControllers, animated: false)
    }

    func test_popToRootViewController_setsReasonsOnRevealedAndPoppedViewControllers() {
        viewControllers[0].appearReason = .tabSelected

        _ = navigationController.popToRootViewController(animated: false)

        XCTAssertEqual(navigationController.viewControllers, [viewControllers[0]])
        XCTAssertEqual(viewControllers[0].appearReason, .revealedByPop)
        XCTAssertEqual(viewControllers[2].disappearReason, .poppedFromNavigationStack)
    }

    func test_popToViewController_setsReasonsOnRevealedAndPoppedViewControllers() {
        viewControllers[1].appearReason = .tabSelected

        _ = navigationController.popToViewController(viewControllers[1], animated: false)

        XCTAssertEqual(navigationController.viewControllers, [viewControllers[0], viewControllers[1]])
        XCTAssertEqual(viewControllers[1].appearReason, .revealedByPop)
        XCTAssertEqual(viewControllers[2].disappearReason, .poppedFromNavigationStack)
    }

    func test_popToRootViewController_rootAlreadyOnTop_keepsReasons() {
        navigationController.setViewControllers([viewControllers[0]], animated: false)
        viewControllers[0].appearReason = .tabSelected
        viewControllers[0].disappearReason = .tabDeselected

        _ = navigationController.popToRootViewController(animated: false)

        XCTAssertEqual(viewControllers[0].appearReason, .tabSelected)
        XCTAssertEqual(viewControllers[0].disappearReason, .tabDeselected)
    }

    // Selecting a tab marks its top view controller `.tabSelected`, which silences its
    // `VisitableDelegate` callbacks. Reselecting the tab pops to the root: the root must
    // then report its appearance, or the session never gives it the web view back.
    func test_popToRootViewController_afterTabSelectionAndPush_rootReportsAppearance() {
        let root = viewControllers[0]
        let delegate = VisitableDelegateSpy()
        root.visitableDelegate = delegate
        navigationController.setViewControllers([root], animated: false)
        let tabBarController = UITabBarController()
        tabBarController.viewControllers = [navigationController]

        navigationController.viewWillDisappear(false)
        navigationController.viewWillAppear(false)
        XCTAssertEqual(root.appearReason, .tabSelected)

        navigationController.pushViewController(viewControllers[1], animated: false)
        _ = navigationController.popToRootViewController(animated: false)
        delegate.reset()
        root.viewWillAppear(false)
        root.viewDidAppear(false)

        XCTAssertEqual(delegate.willAppearCount, 1)
        XCTAssertEqual(delegate.didAppearCount, 1)
    }

    private let baseURL = URL(string: "https://example.com")!
    private var navigationController: HotwireNavigationController!
    private var viewControllers: [VisitableViewController]!
}

// MARK: - VisitableDelegateSpy

private final class VisitableDelegateSpy: VisitableDelegate {
    private(set) var willAppearCount = 0
    private(set) var didAppearCount = 0

    func reset() {
        willAppearCount = 0
        didAppearCount = 0
    }

    func visitableViewWillAppear(_ visitable: Visitable) {
        willAppearCount += 1
    }

    func visitableViewDidAppear(_ visitable: Visitable) {
        didAppearCount += 1
    }

    func visitableViewWillDisappear(_ visitable: Visitable) {}
    func visitableViewDidDisappear(_ visitable: Visitable) {}
    func visitableDidRequestReload(_ visitable: Visitable) {}
    func visitableDidRequestRefresh(_ visitable: Visitable) {}
}
