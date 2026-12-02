//
//  PackageListHeader.swift
//  Sileo
//
//  Created by CoolStar on 7/9/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import UIKit

class PackageListHeader: UICollectionReusableView {
    @IBOutlet weak var label: UILabel?
    @IBOutlet weak var upgradeButton: UIButton?
    @IBOutlet weak var sortIcon: UIImageView?
    @IBOutlet weak var sortHeader: UILabel?
//    @IBOutlet weak var separatorView: UIImageView?
    @IBOutlet weak var sortContainer: UIControl?
    private let titleGlass = SileoGlassView()
    var usesGlassStyle = true {
        didSet {
            if usesGlassStyle != oldValue {
                applyGlassStyle()
                setNeedsLayout()
            }
        }
    }
    var showsTitleGlassOnlyWhenPinned = false {
        didSet {
            if showsTitleGlassOnlyWhenPinned != oldValue {
                updateTitleGlassVisibility(animated: false)
            }
        }
    }
    private(set) var isPinned = false

    private func applyGlassStyle() {
        if let button = upgradeButton as? SileoGlassButton {
            button.glassEnabled = usesGlassStyle
            if usesGlassStyle {
                button.usesGlassForeground = true
            } else {
                button.contentEdgeInsets = .zero
            }
        }
        if !usesGlassStyle, let sort = sortContainer {
            sort.subviews.filter { $0 is SileoGlassView }.forEach { $0.removeFromSuperview() }
        }
        updateTitleGlassVisibility(animated: false)
        updateSileoColors()
    }

    func setPinned(_ pinned: Bool, animated: Bool) {
        guard isPinned != pinned else { return }
        isPinned = pinned
        updateTitleGlassVisibility(animated: animated)
        updateSileoColors()
    }

    private func updateTitleGlassVisibility(animated: Bool) {
        let hasText = !(label?.text?.isEmpty ?? true)
        let shouldShow = usesGlassStyle && hasText && (!showsTitleGlassOnlyWhenPinned || isPinned)
        if !usesGlassStyle || !showsTitleGlassOnlyWhenPinned {
            titleGlass.alpha = 1
            titleGlass.isHidden = !shouldShow
            return
        }
        let targetAlpha: CGFloat = shouldShow ? 1 : 0
        if shouldShow { titleGlass.isHidden = false }
        let apply = {
            self.titleGlass.alpha = targetAlpha
        }
        let finish = {
            if !shouldShow { self.titleGlass.isHidden = true }
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction],
                           animations: apply, completion: { _ in finish() })
        } else {
            apply()
            finish()
        }
    }
    
    override func awakeFromNib() {
        super.awakeFromNib()
        backgroundColor = .clear
        if !SileoGlass.usesNativeGlass { clipsToBounds = false }
        insertSubview(titleGlass, at: 0)
        if let button = upgradeButton as? SileoGlassButton {
            button.glassFont = .systemFont(ofSize: 15, weight: .medium)
            button.glassForegroundColor = .label
        }
        
        sortIcon?.image = UIImage(named: "SortChevron")?.withRenderingMode(.alwaysTemplate)
        
        weak var weakSelf = self
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoThemeManager.sileoChangedThemeNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(weakSelf as Any,
                                               selector: #selector(updateSileoColors),
                                               name: SileoGlassTuning.parametersDidChange,
                                               object: nil)
        updateSileoColors()
    }
    
    @objc func updateSileoColors() {
        let usesGlassText = usesGlassStyle && (!showsTitleGlassOnlyWhenPinned || isPinned)
        label?.textColor = usesGlassText ? SileoGlassTuning.foregroundColor : .sileoLabel
        sortIcon?.tintColor = .sileoLabel
        sortHeader?.textColor = .sileoLabel
    }
    
    public var actionText: String? {
        didSet {
            if let actionText = actionText {
                upgradeButton?.setTitle(actionText, for: .normal)
                upgradeButton?.isHidden = false
            } else {
                upgradeButton?.isHidden = true
            }
            setNeedsLayout()
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        usesGlassStyle = true
        showsTitleGlassOnlyWhenPinned = false
        isPinned = false
        titleGlass.alpha = 1
        upgradeButton?.removeTarget(nil, action: nil, for: .allEvents)
        sortContainer?.removeTarget(nil, action: nil, for: .allEvents)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let label = label else { return }
        let isDate = sortContainer == nil && upgradeButton == nil
        let height: CGFloat = isDate ? 32 : 38
        let y = (bounds.height - height) / 2
        var trailingWidth: CGFloat = 0
        if let button = upgradeButton, !button.isHidden {
            let font = button.titleLabel?.font ?? UIFont.systemFont(ofSize: 15, weight: .medium)
            let textWidth = (button.title(for: .normal) ?? "").size(withAttributes: [.font: font]).width
            if usesGlassStyle {
                trailingWidth = min(bounds.width / 2, max(64, ceil(textWidth) + 28))
            } else {
                button.contentEdgeInsets = .zero
                trailingWidth = min(bounds.width / 2, max(44, ceil(textWidth) + 12))
            }
            button.frame = CGRect(x: bounds.width - 16 - trailingWidth, y: y + 1, width: trailingWidth, height: height - 2)
        }
        if let sort = sortContainer, !sort.isHidden {
            if usesGlassStyle {
                trailingWidth = min(bounds.width / 2, max(76, (sortHeader?.intrinsicContentSize.width ?? 0) + 48))
                sort.frame = CGRect(x: bounds.width - 16 - trailingWidth, y: y + 1, width: trailingWidth, height: height - 2)
                SileoGlass.surface(in: sort)
                sortHeader?.frame = CGRect(x: 12, y: 0, width: trailingWidth - 42, height: sort.bounds.height)
                sortIcon?.frame = CGRect(x: trailingWidth - 26, y: (sort.bounds.height - 12) / 2, width: 14, height: 12)
            } else {
                sort.subviews.filter { $0 is SileoGlassView }.forEach { $0.removeFromSuperview() }
                let textWidth = ceil(sortHeader?.intrinsicContentSize.width ?? 0)
                trailingWidth = min(bounds.width / 2, max(56, textWidth + 24))
                sort.frame = CGRect(x: bounds.width - 16 - trailingWidth, y: y + 1, width: trailingWidth, height: height - 2)
                sortHeader?.frame = CGRect(x: 0, y: 0, width: trailingWidth - 18, height: sort.bounds.height)
                sortIcon?.frame = CGRect(x: trailingWidth - 14, y: (sort.bounds.height - 12) / 2, width: 14, height: 12)
            }
        }
        let maximumWidth = max(0, bounds.width - 32 - (trailingWidth > 0 ? trailingWidth + 12 : 0))
        let horizontalPadding: CGFloat = !usesGlassStyle ? 0 : (isDate ? 8 : 12)
        let measuredTextWidth = label.intrinsicContentSize.width
        if isDate {
            label.lineBreakMode = .byClipping
            label.adjustsFontSizeToFitWidth = true
        }
        let width = min(maximumWidth, ceil(measuredTextWidth) + horizontalPadding * 2)
        titleGlass.frame = CGRect(x: 16, y: y, width: width, height: height)
        updateTitleGlassVisibility(animated: false)
        label.frame = titleGlass.frame.insetBy(dx: horizontalPadding, dy: 5)
    }
}
