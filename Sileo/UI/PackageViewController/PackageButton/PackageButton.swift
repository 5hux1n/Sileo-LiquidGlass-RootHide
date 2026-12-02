//
//  PackageButton.swift
//  Sileo
//
//  Created by CoolStar on 4/20/20.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Foundation
import Evander

class PackageButton: SileoGlassButton {
    
    public var NoAnimation:Bool = false
    var minimumWidthConstraint: NSLayoutConstraint?
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.setup()
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        self.setup()
    }
    
    internal func setup() {
        self.customAlpha = 1.0
        self.isHighlighted = false
        glassFont = UIFont.systemFont(ofSize: 16, weight: .bold)
        glassEnabled = SileoGlass.usesNativeGlass
        glassProminent = SileoGlass.usesNativeGlass
        contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        minimumWidthConstraint = widthAnchor.constraint(greaterThanOrEqualToConstant: 70)
        minimumWidthConstraint?.isActive = true
        tintColor = UINavigationBar.appearance().tintColor
        self.updateStyle()
        
        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
    }
    
    @objc func updateSileoColors() {
        self.tintColor = .tintColor
        self.updateStyle()
    }
    
    public func updateStyle() {
        refreshGlass()
    }

    override func updatePlainAppearance() {
        let color = tintColor ?? .tintColor
        backgroundColor = isHighlighted ? color.withAlphaComponent(0.75) : color
        titleLabel?.font = glassFont
        setTitleColor(.white, for: .normal)
        setTitleColor(.white, for: .disabled)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !glassEnabled { layer.cornerRadius = min(bounds.width, bounds.height) / 2 }
    }
    
    override var isEnabled: Bool {
        didSet {
            self.alpha = isEnabled ? customAlpha * 1.0 : customAlpha * 0.45
        }
    }
    
    public var customAlpha: CGFloat = 1 {
        didSet {
            self.alpha = isEnabled ? customAlpha * 1.0 : customAlpha * 0.45
        }
    }
    
    override func setTitle(_ title: String?, for state: UIControl.State) {
        if title == self.title(for: state) || self.window == nil || self.NoAnimation || UIAccessibility.isReduceMotionEnabled || SileoGlass.usesNativeGlass {
            return super.setTitle(title, for: state)
        } else {
            FRUIView.animateKeyframes(withDuration: 0.25, delay: 0, options: .calculationModeCubicPaced, animations: {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.2) {
                    self.titleLabel?.alpha = 0
                }
                UIView.addKeyframe(withRelativeStartTime: 0.2, relativeDuration: 0.6) {
                    super.setTitle(title, for: state)
                }
                UIView.addKeyframe(withRelativeStartTime: 0.8, relativeDuration: 0.2) {
                    self.titleLabel?.isHidden = false
                    self.titleLabel?.alpha = 1
                }
            }, completion: ((Bool) -> Void)? {_ in
                    self.layoutIfNeeded()
            })
        }
    }
}
