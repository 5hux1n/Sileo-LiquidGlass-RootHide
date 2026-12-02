//
//  FeaturedViewController.swift
//  Sileo
//
//  Created by CoolStar on 8/18/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Foundation
import Evander

final class FeaturedViewController: SileoViewController, UIScrollViewDelegate, FeaturedViewDelegate {
    private static let avatarInset: CGFloat = 2
    private var profileButton: UIButton?
    private let profileImageView = UIImageView()
    @IBOutlet var scrollView: UIScrollView?
    @IBOutlet var activityIndicatorView: UIActivityIndicatorView?
    var featuredView: FeaturedBaseView?
    var cachedData: [String: Any]?
    
    override func viewDidLoad() {
        super.viewDidLoad()

        self.title = String(localizationKey: "Featured_Page")
        navigationItem.titleView = SileoGlassTitleView(title: String(localizationKey: "Featured_Page"))
        self.navigationController?.tabBarItem.title = String(localizationKey: "Featured_Page")
        
        self.setupProfileButton()
        
        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updatePicture),
                                               name: Notification.Name("iCloudProfile"),
                                               object: nil)
        
        FRUIView.animate(withDuration: 0.7, animations: {
            self.activityIndicatorView?.alpha = 0
        }, completion: { _ in
            self.activityIndicatorView?.isHidden = true
        })
    }
    
    private var userAgent: String {
        let cfVersion = String(format: "%.3f", kCFCoreFoundationVersionNumber)
        let bundleName = Bundle.main.infoDictionary?[kCFBundleNameKey as String] ?? ""
        let bundleVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? ""
        let osType = UIDevice.current.kernOSType
        let osRelease = UIDevice.current.kernOSRelease
        return "\(bundleName)/\(bundleVersion)/FeaturedPage CoreFoundation/\(cfVersion) \(osType)/\(osRelease)"
    }
    
    @objc func reloadData() {
        if UIApplication.shared.applicationState == .background {
            return
        }
        #if targetEnvironment(macCatalyst)
        let deviceName = "mac"
        #else
        let deviceName: String
        if DpkgWrapper.architecture.primary == .rootless {
            deviceName = "iphoneos-arm64"
        } else {
            deviceName = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        }
        #endif
        guard let jsonURL = StoreURL("featured-\(deviceName).json") else {
            return
        }
        let agent = self.userAgent 
        let headers: [String: String] = ["User-Agent": agent]
        EvanderNetworking.request(url: jsonURL, type: [String: Any].self, headers: headers, cache: .init(localCache: true, skipNetwork: false)) { [weak self] success, status, error, dict in
            NSLog("SileoLog: Featured request completed \(success) \(status) \(error) \(dict)")
            guard success,
                  let strong = self,
                  let dict = dict else { return }
            if let cachedData = strong.cachedData,
               NSDictionary(dictionary: cachedData).isEqual(to: dict) {
                return
            }
            strong.cachedData = dict
            DispatchQueue.main.async {
                if let minVersion = dict["minVersion"] as? String,
                    minVersion.compare(StoreVersion) == .orderedDescending {
                    strong.versionTooLow()
                }
                
                CanisterResolver.nistercanQueue.async {
                    let packageMan = PackageListManager.shared
                    packageMan.initWait()
                    
                    // Nistercan trolling
                    var packages = [String]()
                    func findPackageInDict(_ dict: [String: Any]) {
                        for (key, value) in dict {
                            if key == "package",
                               let package = value as? String {
                                packages.append(package)
                            } else if let dict = value as? [String: Any] {
                                findPackageInDict(dict)
                            } else if let array = value as? [[String: Any]] {
                                for view in array {
                                    findPackageInDict(view)
                                }
                            }
                        }
                    }
                    findPackageInDict(dict)
                    
                    var nonFound = [String]()
                    for package in packages {
                        if packageMan.newestPackage(identifier: package, repoContext: nil) == nil {
                            nonFound.append(package)
                        }
                    }
                
                    CanisterResolver.shared.batchFetch(nonFound) { change in
                        if change {
                            DispatchQueue.main.async {
                                NotificationCenter.default.post(name: FeaturedPackageView.featuredPackageReload, object: nil)
                            }
                        }
                    }
                }
                            
                strong.featuredView?.removeFromSuperview()
                if let featuredView = FeaturedBaseView.view(dictionary: dict,
                                                            viewController: strong,
                                                            tintColor: nil, isActionable: false) as? FeaturedBaseView {
                    featuredView.delegate = self
                    strong.featuredView?.removeFromSuperview()
                    strong.scrollView?.addSubview(featuredView)
                    strong.featuredView = featuredView
                }
                strong.viewDidLayoutSubviews()
            }
        }
    }
    
    func versionTooLow() {
        let alertController = UIAlertController(title: String(localizationKey: "Sileo_Update_Required.Title", type: .error),
                                                message: String(localizationKey: "Featured_Requires_Sileo_Update", type: .error),
                                                preferredStyle: .alert)
        alertController.addAction(UIAlertAction(title: String(localizationKey: "OK"), style: .cancel, handler: { _ in
            self.dismiss(animated: true, completion: nil)
        }))
        self.present(alertController, animated: true, completion: nil)
    }
    
    @objc func updateSileoColors() {
        statusBarStyle = .default
        profileButton?.tintColor = .tintColor
    }
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        updateSileoColors()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        self.reloadData()
        updateSileoColors()
    }
    
    private class func showXinaWarning() {
        let alert = UIAlertController(title: "XinaA15 no longer supported", message: "XinaA15 is no longer supported by Sileo, as recent changes make it impossible for Sileo to support XinaA15 in a functional manner. Please remove XinaA15 and switch to Fugu15 Max.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Guide", style: .default) { _ in
            UIApplication.shared.open(URL(string: "https://ios.cfw.guide/installing-fugu15max/")!)
            exit(0)
        })
        alert.addAction(UIAlertAction(title: "Close", style: .destructive) { _ in
            exit(0)
        })
        Thread.mainBlock {
            TabBarController.singleton?.present(alert, animated: true)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        self.navigationItem.hidesSearchBarWhenScrolling = true
        scrollView?.contentInsetAdjustmentBehavior = .always
        
        self.navigationController?.navigationBar.superview?.tag = WHITE_BLUR_TAG
        self.navigationController?.navigationBar._hidesShadow = true
        
        if Jailbreak.current == .xina15 {
            Self.showXinaWarning()
        }
        
        FRUIView.animate(withDuration: 0.2) {
            self.profileButton?.alpha = 1.0
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        self.navigationController?.navigationBar._hidesShadow = false
        
        FRUIView.animate(withDuration: 0.2) {
            self.profileButton?.alpha = 0
        }
    }
    
    @objc private func updatePicture() {
        updateProfileImage()
    }
    
    private func windowCheck() {
        guard let tabBarController = UIApplication.shared.windows.first?.rootViewController as? UITabBarController else {
            fatalError("Invalid Storyboard")
        }
        for viewController in tabBarController.viewControllers ?? [] {
            if viewController as? SileoNavigationController != nil { continue }
            if viewController as? SourcesSplitViewController != nil { continue }
            tabBarController.viewControllers?.removeAll(where: { $0 == viewController })
        }
        if tabBarController.viewControllers?.count ?? 0 >= 6 {
            fatalError("Invalid View Controllers")
        }
    }
    
    private func updateProfileImage() {
        profileImageView.image = UIImage(named: "User")?.withRenderingMode(.alwaysTemplate)
        if UserDefaults.standard.bool(forKey: "iCloudProfile", fallback: true),
            let image = ICloudPFPHandler.refreshiCloudPicture({ [weak self] image in
                DispatchQueue.main.async {
                    if UserDefaults.standard.bool(forKey: "iCloudProfile", fallback: true) {
                        self?.profileImageView.image = image
                    }
                }
            }) {
            profileImageView.image = image
        }
    }
    
    func setupProfileButton() {
        let size = SileoGlass.navigationCapsuleHeight
        let profileButton = SileoGlassButton(frame: CGRect(x: 0, y: 0, width: size, height: size))
        profileButton.usesNavigationBarSizing = true
        profileButton.tintColor = .tintColor
        let avatarSize = size - Self.avatarInset * 2
        profileImageView.translatesAutoresizingMaskIntoConstraints = false
        profileImageView.contentMode = .scaleAspectFill
        profileImageView.layer.cornerRadius = avatarSize / 2
        profileImageView.clipsToBounds = true
        profileImageView.isUserInteractionEnabled = false
        profileButton.addSubview(profileImageView)
        NSLayoutConstraint.activate([
            profileButton.widthAnchor.constraint(equalToConstant: size),
            profileImageView.widthAnchor.constraint(equalToConstant: avatarSize),
            profileImageView.heightAnchor.constraint(equalToConstant: avatarSize),
            profileImageView.centerXAnchor.constraint(equalTo: profileButton.centerXAnchor),
            profileImageView.centerYAnchor.constraint(equalTo: profileButton.centerYAnchor)
        ])
        updateProfileImage()
        windowCheck()
        
        profileButton.addTarget(self, action: #selector(FeaturedViewController.showProfile(_:)), for: .touchUpInside)
        profileButton.accessibilityLabel = String(localizationKey: "Settings")
        profileButton.accessibilityIgnoresInvertColors = true
        
        navigationItem.rightBarButtonItem = SileoGlass.navigationItem(customView: profileButton)
        self.profileButton = profileButton
    }
    
    @objc func showProfile(_ sender: Any?) {
        let profileViewController = SettingsViewController(style: .grouped)
        let navController = SettingsNavigationController(rootViewController: profileViewController)
        self.present(navController, animated: true, completion: nil)
    }
    
    public func showPackage(_ package: Package?) {
        guard let package = package else { return }
        self.navigationController?.pushViewController(NativePackageViewController.viewController(for: package), animated: true)
    }
    
    func subviewHeightChanged() {
        self.viewDidLayoutSubviews()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        if let featuredHeight = featuredView?.depictionHeight(width: self.view.bounds.width) {
            scrollView?.contentSize = CGSize(width: self.view.bounds.width, height: featuredHeight)
        
            featuredView?.frame = CGRect(origin: .zero, size: CGSize(width: self.view.bounds.width, height: featuredHeight))
        }
        
        self.view.updateConstraintsIfNeeded()
    }
}
