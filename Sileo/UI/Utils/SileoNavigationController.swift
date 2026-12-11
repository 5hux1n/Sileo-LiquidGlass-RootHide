//
//  SileoNavigationController.swift
//  Sileo
//
//  Created by CoolStar on 7/27/20.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import UIKit

class SileoNavigationController: UINavigationController, UIGestureRecognizerDelegate {
    override func viewDidLoad() {
        super.viewDidLoad()
        navigationBar.preservesSuperviewLayoutMargins = true
        // A custom back item makes UIKit's default pop delegate reject edge swipes.
        interactivePopGestureRecognizer?.delegate = self
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === interactivePopGestureRecognizer else { return true }
        return viewControllers.count > 1 && transitionCoordinator == nil
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        refreshGlassScrollTracking()
    }

    override func pushViewController(_ viewController: UIViewController, animated: Bool) {
        super.pushViewController(viewController, animated: animated)
        if viewControllers.count > 1 {
            installSizedBackButtonIfNeeded(for: viewController)
        }
        scheduleGlassScrollTracking()
    }

    @discardableResult
    override func popViewController(animated: Bool) -> UIViewController? {
        let popped = super.popViewController(animated: animated)
        scheduleGlassScrollTracking()
        return popped
    }

    @discardableResult
    override func popToViewController(_ viewController: UIViewController, animated: Bool) -> [UIViewController]? {
        let popped = super.popToViewController(viewController, animated: animated)
        scheduleGlassScrollTracking()
        return popped
    }

    @discardableResult
    override func popToRootViewController(animated: Bool) -> [UIViewController]? {
        let popped = super.popToRootViewController(animated: animated)
        scheduleGlassScrollTracking()
        return popped
    }

    override func setViewControllers(_ viewControllers: [UIViewController], animated: Bool) {
        super.setViewControllers(viewControllers, animated: animated)
        for viewController in viewControllers.dropFirst() {
            installSizedBackButtonIfNeeded(for: viewController)
        }
        scheduleGlassScrollTracking()
    }

    private func installSizedBackButtonIfNeeded(for viewController: UIViewController) {
        let item = viewController.navigationItem
        guard item.leftBarButtonItem == nil, !item.hidesBackButton else { return }
        item.hidesBackButton = true
        item.leftBarButtonItem = SileoNavigationBar.makeBackButton(
            target: self,
            action: #selector(popFromGlassBackButton(_:))
        )
    }

    private func scheduleGlassScrollTracking() {
        if let coordinator = transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                self?.refreshGlassScrollTracking()
            }
        }
        DispatchQueue.main.async { [weak self] in
            self?.refreshGlassScrollTracking()
        }
    }

    func refreshGlassScrollTracking() {
        let root = topViewController?.viewIfLoaded
        (navigationBar as? SileoNavigationBar)?.followGlassScrollView(in: root)
        if let tabBar = tabBarController?.tabBar as? TabBar,
           tabBarController?.selectedViewController === self ||
            tabBarController?.selectedViewController?.children.contains(self) == true {
            tabBar.followGlassScrollView(in: root)
        }
    }

    override var childForStatusBarStyle: UIViewController? {
        viewControllers.last
    }

    @objc func popFromGlassBackButton(_ sender: UIButton) {
        guard viewControllers.count > 1 else { return }
        popViewController(animated: true)
    }
    
    public var rootViewController: UIViewController?
    
    override public init(rootViewController: UIViewController) {
        super.init(navigationBarClass: SileoNavigationBar.self, toolbarClass: SileoGlassToolbar.self)
        viewControllers = [rootViewController]
        self.rootViewController = rootViewController
    }
    
    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }
}
