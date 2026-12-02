//
//  TabBarController.swift
//  Sileo
//
//  Created by CoolStar on 4/20/20.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Foundation
import LNPopupController
import Evander

class TabBarController: UITabBarController, UITabBarControllerDelegate, LNPopupPresentationDelegate {
    static var singleton: TabBarController?
    private var downloadsController: UINavigationController?
    private(set) public var popupIsPresented = false
    private var popupLock = DispatchSemaphore(value: 1)
    private var didStartPackageChecks = false
    private var shouldSelectIndex = -1
    private var fuckedUpSources = false
    private var allTabViewControllers: [UIViewController] = []
//    private let ipadModeMinWidth = CGFloat(752) //debug
    private let ipadModeMinWidth = CGFloat(768)

    var sourcesSplitViewController: SourcesSplitViewController? {
        viewControllers?.compactMap { $0 as? SourcesSplitViewController }.first
    }

    var installedPackagesNavigationController: SileoNavigationController? {
        viewControllers?.compactMap { controller -> SileoNavigationController? in
            guard let nav = controller as? SileoNavigationController,
                  let packageList = nav.viewControllers.first as? PackageListViewController,
                  !packageList.showSearchField else { return nil }
            return nav
        }.first
    }

    var searchNavigationController: SileoNavigationController? {
        viewControllers?.compactMap { controller -> SileoNavigationController? in
            guard let nav = controller as? SileoNavigationController,
                  let packageList = nav.viewControllers.first as? PackageListViewController,
                  packageList.showSearchField else { return nil }
            return nav
        }.first
    }

    private func refreshQueueEntry() {
        guard let bar = tabBar as? TabBar else { return }
        bar.queueEntryHidden = UIDevice.current.userInterfaceIdiom == .phone &&
            (popupIsPresented || popupPresentationState != .barHidden)
        if isViewLoaded { bar.layoutFloatingQueueButton(in: view) }
    }
    
    private var popupQueueLock = DispatchSemaphore(value: 1)
    private static let popupQueueContext = 50
    private static let popupQueueKey = DispatchSpecificKey<Int>()
    private static let popupQueue: DispatchQueue = {
        let queue = DispatchQueue(label: "Sileo.PopupQueue", qos: .userInitiated)
        queue.setSpecific(key: popupQueueKey, value: popupQueueContext)
        return queue
    }()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        delegate = self
        TabBarController.singleton = self
        allTabViewControllers = viewControllers ?? []
        if let bar = tabBar as? TabBar {
            bar.onSelectItem = { [weak self] index in
                guard let self = self, let controllers = self.viewControllers,
                      controllers.indices.contains(index), controllers[index].tabBarItem.isEnabled,
                      self.tabBarController(self, shouldSelect: controllers[index]) else { return }
                self.selectedIndex = index
                self.tabBarController(self, didSelect: controllers[index])
            }
            bar.onOpenQueue = { [weak self] in self?.presentPopupController() }
            bar.onOpenGlassSettings = { [weak self] in
                guard let self = self, self.presentedViewController == nil else { return }
                let settings = SileoGlassTuningViewController(style: .grouped)
                let navigation = SileoNavigationController(rootViewController: settings)
                navigation.modalPresentationStyle = .fullScreen
                self.present(navigation, animated: true)
            }
        }
        applyFeaturedTabVisibility()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(applyFeaturedTabVisibility),
                                               name: Notification.Name(TabBar.hideFeaturedTabPreferenceKey),
                                               object: nil)
        
        downloadsController = SileoNavigationController(rootViewController: DownloadManager.shared.viewController)
        downloadsController?.isNavigationBarHidden = true
        downloadsController?.popupItem.title = ""
        downloadsController?.popupItem.subtitle = ""
        popupPresentationDelegate = self
        
        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
        updateSileoColors()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !didStartPackageChecks {
            didStartPackageChecks = true
            runStartupChecks()
        }
        
        self.updatePopup()
    }
    
    func presentFromVisibleController(_ controller: UIViewController, completion: (() -> Void)? = nil) {
        var presenter: UIViewController = self
        while let modal = presenter.presentedViewController { presenter = modal }
        if let transition = presenter.transitionCoordinator,
           transition.animate(alongsideTransition: nil, completion: { [weak self] _ in
               DispatchQueue.main.async { self?.presentFromVisibleController(controller, completion: completion) }
           }) { return }
        presenter.present(controller, animated: true, completion: completion)
    }

    private func checkCanisterPrivacy() {
        let canisterURL = URL(string: "https://api.canister.me/v2/")!
        EvanderNetworking.request(url: canisterURL, type: [String: Any].self) { _, _, _, dict in
            guard let dict = dict,
                  let data = dict["data"] as? [String: Any],
                  let info = data["reference"] as? [String: Any],
                  let privacy_policy = info["privacy_policy"] as? String,
                  let privacyURL = URL(string: privacy_policy)  else {
                return
            }
            let changedDate = info["privacy_updated"] as? String
            if UserDefaults.standard.object(forKey: "CanisterIngest") == nil || changedDate != UserDefaults.standard.string(forKey: "CanisterUpdateDate") {
                UserDefaults.standard.setValue(changedDate, forKey: "CanisterUpdateDate")
                DispatchQueue.main.async { [self] in
                    let vc = PrivacyViewController.viewController(privacyLink: privacyURL)
                    self.presentFromVisibleController(vc)
                }
            }
        }
    }

    private func runStartupChecks() {
        #if targetEnvironment(simulator) || TARGET_SANDBOX
        checkCanisterPrivacy()
        #else
        DispatchQueue.global(qos: .utility).async {
            PackageListManager.shared.initWait()
            let fixable: [pkgstatus] = [.unpacked, .halfconfigured, .triggersawaited, .triggerspending]
            let broken = PackageListManager.shared.installedPackages.values.contains { $0.eFlag == .ok && fixable.contains($0.status) }
            let needsRepair = !UserDefaults.standard.bool(forKey: "uicacheRequired") && (DpkgWrapper.dpkgInterrupted() || broken)
            guard needsRepair else {
                DownloadManager.shared.reloadData(recheckPackages: true)
                DispatchQueue.main.async { self.checkCanisterPrivacy() }
                return
            }
            DispatchQueue.main.async {
                let alert = UIAlertController(title: String(localizationKey: "FixingDpkg.Title", type: .error),
                                              message: String(localizationKey: "FixingDpkg.Body", type: .error),
                                              preferredStyle: .alert)
                self.presentFromVisibleController(alert) {
                    DispatchQueue.global(qos: .utility).async {
                        let (status, output, errors) = spawnAsRoot(args: [CommandPath.dpkg, "--configure", "-a"])
                        PackageListManager.shared.reloadInstalled()
                        DownloadManager.shared.reloadData(recheckPackages: true)
                        DispatchQueue.main.async {
                            alert.dismiss(animated: true) {
                                if status != 0 {
                                    let log = NSMutableAttributedString(string: output + "\n",
                                        attributes: [.foregroundColor: Dusk.foregroundColor])
                                    log.append(NSAttributedString(string: errors, attributes: [.foregroundColor: Dusk.errorColor]))
                                    let details = SourcesErrorsViewController(nibName: "SourcesErrorsViewController", bundle: nil)
                                    details.attributedString = log
                                    let nav = SileoNavigationController(rootViewController: details)
                                    nav.navigationBar.barStyle = .blackTranslucent
                                    nav.modalPresentationStyle = .formSheet
                                    self.presentFromVisibleController(nav) { self.checkCanisterPrivacy() }
                                } else {
                                    self.checkCanisterPrivacy()
                                }
                            }
                        }
                    }
                }
            }
        }
        #endif
    }

    @objc private func applyFeaturedTabVisibility() {
        guard !allTabViewControllers.isEmpty else { return }
        let previousSelected = selectedViewController
        let filtered: [UIViewController]
        if TabBar.hidesFeaturedTab {
            filtered = allTabViewControllers.filter { controller in
                guard let nav = controller as? UINavigationController else { return true }
                return !(nav.viewControllers.first is FeaturedViewController)
            }
        } else {
            filtered = allTabViewControllers
        }
        if viewControllers != filtered {
            setViewControllers(filtered, animated: false)
            if let previousSelected = previousSelected, filtered.contains(previousSelected) {
                selectedViewController = previousSelected
            } else {
                selectedIndex = 0
            }
        }
        if let bar = tabBar as? TabBar {
            bar.searchItem = searchNavigationController?.tabBarItem
            bar.setNeedsLayout()
        }
        refreshGlassScrollTracking(for: selectedViewController)
    }

    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        shouldSelectIndex = tabBarController.selectedIndex
        return true
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        if shouldSelectIndex == tabBarController.selectedIndex {
            if let splitViewController = viewController as? UISplitViewController {
                if let navController = splitViewController.viewControllers[0] as? UINavigationController {
                    navController.popToRootViewController(animated: true)
                }
            }
        }
        if viewController === searchNavigationController && shouldSelectIndex == tabBarController.selectedIndex {
            if let navController = viewController as? SileoNavigationController,
               let packageList = navController.viewControllers.first as? PackageListViewController {
                packageList.searchController.searchBar.becomeFirstResponder()
            }
        }
        if viewController === installedPackagesNavigationController && shouldSelectIndex == tabBarController.selectedIndex {
            if let navController = viewController as? SileoNavigationController,
               let packageList = navController.viewControllers.first as? PackageListViewController,
               let collectionView = packageList.collectionView {
                let yVal = -1 * collectionView.adjustedContentInset.top
                collectionView.setContentOffset(CGPoint(x: 0, y: yVal), animated: true)
            }
        }
        if viewController === sourcesSplitViewController && !fuckedUpSources {
            if let sourcesSVC = viewController as? UISplitViewController,
               let sourcesNaVC = sourcesSVC.viewControllers[0] as? SileoNavigationController {
                if sourcesNaVC.presentedViewController == nil {
                    sourcesNaVC.popToRootViewController(animated: false)
                }
            }
            fuckedUpSources = true
        }
        if viewController as? SileoNavigationController != nil {
            refreshGlassScrollTracking(for: viewController)
            return
        }
        if viewController as? SourcesSplitViewController != nil {
            refreshGlassScrollTracking(for: viewController)
            return
        }
        fatalError("View Controller mismatch")
    }

    private func refreshGlassScrollTracking(for controller: UIViewController?) {
        var target = controller
        if let split = target as? UISplitViewController {
            target = split.viewControllers.last
        }
        if let nav = target as? SileoNavigationController {
            nav.refreshGlassScrollTracking()
        } else if let nav = target as? UINavigationController {
            (tabBar as? TabBar)?.followGlassScrollView(in: nav.topViewController?.viewIfLoaded)
        } else {
            (tabBar as? TabBar)?.followGlassScrollView(in: target?.viewIfLoaded)
        }
    }
    
    func presentPopup() {
        presentPopup(completion: nil)
    }
    
    func presentPopup(animated:Bool = true, completion: (() -> Void)?) {
        presentPopup(openImmediately: false, animated: animated, completion: completion)
    }

    private func presentPopup(openImmediately: Bool, animated: Bool, completion: (() -> Void)?) {
        NSLog("SileoLog: TabBarController.presentPopup \(popupIsPresented), \(downloadsController), \(completion)")

        guard let downloadsController = downloadsController, !popupIsPresented else {
            if let completion = completion {
                completion()
            }
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }
        
        popupIsPresented = true
        refreshQueueEntry()
        configurePopupBar()

        TabBarController.popupQueue.async {
            self.popupQueueLock.wait()
            DispatchQueue.main.async {
                self.presentPopupBar(withContentViewController: downloadsController,
                                     openPopup: openImmediately,
                                     animated: animated) {
                    completion?()
                    self.refreshQueueEntry()
                    self.popupQueueLock.signal()
                }
            }
        }

        self.updateSileoColors()
    }

    private func configurePopupBar() {
        self.popupContentView.popupCloseButtonAutomaticallyUnobstructsTopBars = false
        self.popupContentView.popupCloseButtonStyle = .chevron
        self.popupInteractionStyle = .drag
        if UIDevice.current.userInterfaceIdiom == .phone {
            self.popupBar.customBarViewController = QueuePopupBar()
            self.popupBar.isTranslucent = true
            self.popupBar.backgroundColor = .clear
            self.popupBar.isHidden = true
            self.popupBar.toolbar.isHidden = true
            self.popupBar.clipsToBounds = true
            self.popupBar.isInlineWithTabBar = false
            self.popupBar.progressViewStyle = .none
        } else {
            self.popupBar.toolbar.tag = WHITE_BLUR_TAG
            self.popupBar.barStyle = .prominent
            self.popupBar.toolbar.setBackgroundImage(nil, forToolbarPosition: .any, barMetrics: .default)
            self.popupBar.tabBarHeight = self.tabBar.frame.height
            if UIDevice.current.userInterfaceIdiom == .pad {
                self.popupBar.isInlineWithTabBar = true
                self.popupBar.tabBarHeight += 1
            }
            self.popupBar.progressViewStyle = .bottom
        }
        self.updateSileoColors()
    }
    
    func dismissPopup() {
        dismissPopup(completion: nil)
    }
    
    func dismissPopup(animated:Bool = true, completion: (() -> Void)?) {
        NSLog("SileoLog: TabBarController.dismissPopup \(popupIsPresented) \(completion)")

        guard popupIsPresented || popupPresentationState == .barPresented else {
            if let completion = completion {
                completion()
            }
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }
        
        popupIsPresented = false
        refreshQueueEntry()
            
        TabBarController.popupQueue.async {
            self.popupQueueLock.wait()
            DispatchQueue.main.async {
                self.dismissPopupBar(animated: animated) {
                    completion?()
                    self.refreshQueueEntry()
                    self.popupQueueLock.signal()
                }
            }
        }
    }

    private func presentPopupIfNeeded(animated: Bool, completion: (() -> Void)?) {
        guard UIDevice.current.userInterfaceIdiom != .phone else {
            // Phones use the floating queue button as the only collapsed queue entry.
            // If an older/stale compact LNPopup bar is still present, remove it while
            // preserving a queue panel the user has explicitly opened.
            if popupPresentationState == .barPresented {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self,
                          self.popupPresentationState == .barPresented else { return }
                    self.dismissPopup(animated: false, completion: nil)
                }
            }
            completion?()
            return
        }
        presentPopup(animated: animated, completion: completion)
    }

    func popupPresentationControllerDidClosePopup(_ popupPresentationController: UIViewController, animated: Bool) {
        guard UIDevice.current.userInterfaceIdiom == .phone, popupIsPresented else { return }
        dismissPopup(animated: animated, completion: nil)
    }
    
    func presentPopupController() {
        self.presentPopupController(completion: nil)
    }
    
    func presentPopupController(completion: (() -> Void)?) {
        NSLog("SileoLog: TabBarController.presentPopupController \(completion)")

        guard popupIsPresented else {
            if UIDevice.current.userInterfaceIdiom == .phone {
                presentPopup(openImmediately: true, animated: true, completion: completion)
                return
            }
            if let completion = completion {
                completion()
            }
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }
        
        self.openPopup(animated: true, completion: completion)
    }
    
    func dismissPopupController() {
        self.dismissPopupController(completion: nil)
    }
    
    func dismissPopupController(completion: (() -> Void)?) {
        NSLog("SileoLog: TabBarController.dismissPopupController \(completion)")

        guard popupIsPresented else {
            completion?()
            return
        }
        
        popupLock.wait()
        defer {
            popupLock.signal()
        }

        let dismissBar = UIDevice.current.userInterfaceIdiom == .phone
        if dismissBar { popupIsPresented = false }
        TabBarController.popupQueue.async {
            self.popupQueueLock.wait()
            DispatchQueue.main.async {
                let finished = {
                    completion?()
                    self.refreshQueueEntry()
                    self.popupQueueLock.signal()
                }
                if dismissBar {
                    self.dismissPopupBar(animated: true, completion: finished)
                } else {
                    self.closePopup(animated: true, completion: finished)
                }
            }
        }
    }
    
    func updatePopup() {
        updatePopup(completion: nil)
    }
    
    func updatePopup(animated:Bool = true, completion: (() -> Void)? = nil, bypass: Bool = false) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.updatePopup(animated: animated, completion: completion, bypass: bypass) }
            return
        }
        defer {
            let status = [downloadsController?.popupItem.title, downloadsController?.popupItem.subtitle]
                .compactMap { $0 }.joined(separator: ", ")
            let bar = tabBar as? TabBar
            bar?.updateQueue(count: DownloadManager.shared.operationCount(), status: status)
            refreshQueueEntry()
        }
        func hideRegardless() {
            if UIDevice.current.userInterfaceIdiom == .pad && self.view.frame.width >= ipadModeMinWidth {
                downloadsController?.popupItem.title = String(localizationKey: "Queued_Package_Status")
                downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), 0)
                self.dismissPopupController()
                self.presentPopup(animated: animated, completion: completion)
            } else {
                self.dismissPopup(animated: animated, completion: completion)
            }
        }
//we should never dismiss the popup if the queue is not empty (will cause TabBar to never display anymore)
//        if bypass {
//            hideRegardless()
//            return
//        }
        
        let manager = DownloadManager.shared
        NSLog("SileoLog: updatePopup(\(completion),\(bypass)) : \(self.view.frame.width) : queueRunning=\(manager.queueRunning) aptRunning=\(manager.aptRunning)  aptFinished=\(manager.aptFinished) operationCount=\(manager.operationCount()) downloading=\(manager.downloadingPackages()) ready=\(manager.readyPackages()) installing=\(manager.installingPackages()) uninstalling=\(manager.uninstallingPackages()) verifyComplete=\(manager.verifyComplete())")
//        Thread.callStackSymbols.forEach{NSLog("SileoLog: updatePopup callstack=\($0)")}
        
        if manager.operationCount() == 0 {
            assert(manager.queueRunning == false)
            
            //requires async due the deadlock: dismissPopupController->(LNPopupController)->viewDidLayoutSubviews->updatePopup->dismissPopup on iphone mode on ipad
            DispatchQueue.main.async {
                hideRegardless()
            }
        }
        else if !manager.queueRunning {
            downloadsController?.popupItem.title = String(localizationKey: "Queued_Package_Status")
            downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.operationCount())
            downloadsController?.popupItem.progress = 0
            self.presentPopupIfNeeded(animated: animated, completion: completion)
        }
        else if manager.aptFinished {
            downloadsController?.popupItem.title = String(localizationKey: "Done")
            downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.operationCount())
            downloadsController?.popupItem.progress = 0
            self.presentPopupIfNeeded(animated: animated, completion: completion)
        }
        else if manager.aptRunning {
            if manager.installingPackages() > 0 {
                downloadsController?.popupItem.title = String(localizationKey: "Installing_Package_Status")
                downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.installingPackages())
                downloadsController?.popupItem.progress = 0
                self.presentPopupIfNeeded(animated: animated, completion: completion)
            } else if manager.uninstallingPackages() > 0 {
                downloadsController?.popupItem.title = String(localizationKey: "Removal_Queued_Package_Status")
                downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.uninstallingPackages())
                downloadsController?.popupItem.progress = 0
                self.presentPopupIfNeeded(animated: animated, completion: completion)
            }
        }
        else {
            if manager.downloadingPackages() > 0 {
                downloadsController?.popupItem.title = String(localizationKey: "Downloading_Package_Status")
                downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.downloadingPackages())
                downloadsController?.popupItem.progress = 0
                self.presentPopupIfNeeded(animated: animated, completion: completion)
            } else if manager.verifyComplete() {
                downloadsController?.popupItem.title = String(localizationKey: "Ready_Status")
                downloadsController?.popupItem.subtitle = String(format: String(localizationKey: "Package_Queue_Count"), manager.operationCount())
                downloadsController?.popupItem.progress = 0
                self.presentPopupIfNeeded(animated: animated, completion: completion)
            }
        }
    }
    
    override var bottomDockingViewForPopupBar: UIView? {
        if UIDevice.current.userInterfaceIdiom == .phone, self.tabBar.superview !== self.view {
            return nil
        }
        return self.tabBar
    }
    
    override var defaultFrameForBottomDockingView: CGRect {
        NSLog("SileoLog: TabBarController.defaultFrameForBottomDockingView")
        var tabBarFrame = self.tabBar.frame
        tabBarFrame.origin.y = self.view.bounds.height - tabBarFrame.height
        if UIDevice.current.userInterfaceIdiom == .pad {
            tabBarFrame.origin.x = 0
            tabBarFrame.size.width = self.view.bounds.width
            if tabBarFrame.width >= ipadModeMinWidth {
                tabBarFrame.size.width -= 320
            }
        }
        return tabBarFrame
    }
    
    override var insetsForBottomDockingView: UIEdgeInsets {
        if UIDevice.current.userInterfaceIdiom == .pad {
            if self.view.bounds.width < ipadModeMinWidth {
                return .zero
            }
            return UIEdgeInsets(top: self.tabBar.frame.height, left: self.view.bounds.width - 320, bottom: 0, right: 0)
        }
        return .zero
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        updateSileoColors()
    }
    
    @objc func updateSileoColors() {
        (tabBar as? TabBar)?.refreshGlassAppearance()
        if UIColor.isDarkModeEnabled {
            self.popupBar.systemBarStyle = .black
            self.popupBar.toolbar.barStyle = .black
        } else {
            self.popupBar.systemBarStyle = .default
            self.popupBar.toolbar.barStyle = .default
        }
    }
    
    override func viewDidLayoutSubviews() {
        NSLog("SileoLog: TabBarController.viewDidLayoutSubviews")
        super.viewDidLayoutSubviews()
        self.tabBar.itemPositioning = .centered
        refreshGlassScrollTracking(for: selectedViewController)
        refreshQueueEntry()
        if UIDevice.current.userInterfaceIdiom == .pad {
            self.updatePopup(animated: false)
        }
    }
    
    public func displayError(_ string: String) {
        if !Thread.isMainThread {
            DispatchQueue.main.async {
                self.displayError(string)
            }
            return
        }
        let alertController = UIAlertController(title: String(localizationKey: "Unknown", type: .error), message: string, preferredStyle: .alert)
        alertController.addAction(UIAlertAction(title: String(localizationKey: "OK"), style: .default))
        self.present(alertController, animated: true, completion: nil)
    }
}

/// LNPopup continues to own the queue panel and dismissal; the entry now lives in TabBar.
private final class QueuePopupBar: LNPopupCustomBarViewController {
    override var wantsDefaultTapGestureRecognizer: Bool { false }
    override var wantsDefaultPanGestureRecognizer: Bool { false }
    override var wantsDefaultHighlightGestureRecognizer: Bool { false }

    override func viewDidLoad() {
        super.viewDidLoad()
        preferredContentSize = .zero
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
    }
}
