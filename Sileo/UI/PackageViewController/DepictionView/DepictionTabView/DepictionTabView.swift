//
//  DepictionTabView.swift
//  Sileo
//
//  Created by CoolStar on 7/6/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Foundation
import Evander

class DepictionTabView: DepictionBaseView, DepictionTabControlContainer {
    var tabViews: [DepictionTabControl] = []
    var tabContentViews: [DepictionBaseView] = []

    var tabView: UIView?
    var tabViewSeparator: UIView?
    var tabViewHighlight: UIView?
    private let glass = SileoGlassView(region: .packageDetails)

    required init?(dictionary: [String: Any], viewController: UIViewController, tintColor: UIColor, isActionable: Bool) {
        guard let tabs = dictionary["tabs"] as? [[String: Any]] else {
            return nil
        }

        for tab in tabs {
            guard (tab["tabname"] as? String) != nil else {
                return nil
            }
            guard (tab["class"] as? String) != nil else {
                return nil
            }
        }

        super.init(dictionary: dictionary, viewController: viewController, tintColor: tintColor, isActionable: isActionable)
        tabView = UIView(frame: .zero)
        addSubview(tabView!)
        tabView?.addSubview(glass)

        for tab in tabs {
            guard let tabName = tab["tabname"] as? String else {
                continue
            }

            let tabControl = DepictionTabControl(text: tabName)

            if let view = DepictionBaseView.view(dictionary: tab, viewController: viewController, tintColor: tintColor, isActionable: isActionable) {
                tabViews.append(tabControl)
                tabView?.addSubview(tabControl)
                tabContentViews.append(view)
            }
        }

        if tabViews.count == 0 {
            return nil
        }

        tabViewSeparator = UIView(frame: .zero)
        tabViewSeparator?.backgroundColor = .sileoSeparatorColor
        
        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
        
        tabView?.addSubview(tabViewSeparator!)

        tabViewHighlight = UIView(frame: .zero)
        tabView?.insertSubview(tabViewHighlight!, aboveSubview: glass)
        updateSelectionColor()
        for name in [SileoGlassTuning.parametersDidChange, UIAccessibility.reduceTransparencyStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updateSelectionColor), name: name, object: nil)
        }

        activeTab = 0
    }

    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        tabView?.frame = CGRect(x: 8, y: 2, width: max(0, bounds.width - 16), height: 44)
        glass.frame = tabView?.bounds ?? .zero
        tabView?.accessibilityTraits = .tabBar

        let activeTab = tabViews[self.activeTab]
        activeTab.highlighted = true

        let activeTabContent = tabContentViews[self.activeTab]
        self.addSubview(activeTabContent)

        let tabCount = CGFloat(tabViews.count)

        let width = (tabView?.bounds.width ?? 0) / tabCount
        for (index, tabControl) in tabViews.enumerated() {
            let position = effectiveUserInterfaceLayoutDirection == .rightToLeft ? tabViews.count - 1 - index : index
            tabControl.frame = CGRect(x: CGFloat(position) * width, y: 0, width: width, height: 44)

            if tabControl != activeTab {
                tabControl.highlighted = false
            }
        }

        for tabContent in tabContentViews where tabContent != activeTabContent && self.subviews.contains(tabContent) {
            tabContent.removeFromSuperview()
        }

        updateSelectionColor()
        let selectionFrame = activeTab.frame.insetBy(dx: min(3, activeTab.frame.width / 2), dy: 3)
        tabViewHighlight?.layer.cornerRadius = min(selectionFrame.width, selectionFrame.height) / 2
        if #available(iOS 13.0, *) { tabViewHighlight?.layer.cornerCurve = .circular }
        tabViewSeparator?.isHidden = true
        tabViewHighlight?.frame = selectionFrame
        UIView.performWithoutAnimation {
            activeTabContent.frame = CGRect(x: 0, y: 48, width: self.bounds.width, height: activeTabContent.depictionHeight(width: self.bounds.width))
            activeTabContent.layoutSubviews()
        }

    }

    func tabTapped(_ tab: DepictionTabControl) {
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.35, delay: 0,
                       usingSpringWithDamping: 0.85, initialSpringVelocity: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.activeTab = self.tabViews.firstIndex(of: tab) ?? 0
        }
    }

    var activeTab: Int = 0 {
        didSet {
            self.subviewHeightChanged()
        }
    }

    override func subviewHeightChanged() {
        self.layoutSubviews()
        super.subviewHeightChanged()
    }

    override func depictionHeight(width: CGFloat) -> CGFloat {
        var height = CGFloat(48)

        let depictionView = tabContentViews[activeTab]
        height += depictionView.depictionHeight(width: width)
        return height
    }
    
    @objc private func updateSelectionColor() {
        tabViewHighlight?.backgroundColor = SileoGlassTuning.selectionColor(for: traitCollection)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateSelectionColor()
    }

    @objc func updateSileoColors() {
        tabViewSeparator?.backgroundColor = .sileoSeparatorColor
    }
    
    override var isHighlighted: Bool {
        didSet {
            if isActionable {
                for view in tabContentViews {
                    view.isHighlighted = self.isHighlighted
                }
            }
        }
    }
}
