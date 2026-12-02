// Owned item geometry keeps UIKit and the queue panel from laying out the same glass twice.
import UIKit
import Evander

class TabBar: UITabBar, UIGestureRecognizerDelegate {
    static let separateSearchPreferenceKey = "SeparateTabBarSearch"
    static var showsSeparateSearch: Bool {
        UserDefaults.standard.bool(forKey: separateSearchPreferenceKey, fallback: true)
    }
    static let hideTitlesPreferenceKey = "HideTabBarTitles"
    static var hidesTabTitles: Bool {
        UserDefaults.standard.bool(forKey: hideTitlesPreferenceKey, fallback: false)
    }
    static let hideFeaturedTabPreferenceKey = "HideFeaturedTab"
    static var hidesFeaturedTab: Bool {
        UserDefaults.standard.bool(forKey: hideFeaturedTabPreferenceKey, fallback: true)
    }
    private static var selectionInset: CGFloat { 4 }
    private static var itemInset: CGFloat { 3 }

    private let content = UIView()
    private let scrollFade = CAGradientLayer()
    private weak var glassScrollView: UIScrollView?
    private var scrollObservations: [NSKeyValueObservation] = []
    private let glass = SileoGlassView(region: .tabBar)
    private let searchGlass = SileoGlassView(region: .tabBar)
    private let selection = UIView()
    private let queueButton = SileoGlassButton()
    private let queueBadge = UILabel()
    private var itemViews: [GlassTabItemView] = []
    private var displayedItem: UITabBarItem?
    private var lensDragStartCenterX: CGFloat = 0
    private var draggedLensCenterX: CGFloat?
    private var settlesLensAfterDrag = false
    private lazy var lensDrag = UIPanGestureRecognizer(target: self, action: #selector(dragSelectionLens(_:)))
    private weak var floatingContainer: UIView?
    weak var searchItem: UITabBarItem?
    var onSelectItem: ((Int) -> Void)?
    var onOpenQueue: (() -> Void)?
    var onOpenGlassSettings: (() -> Void)?
    var queueVisible = false { didSet { if queueVisible != oldValue { setNeedsLayout() } } }
    var queueEntryHidden = false { didSet { if queueEntryHidden != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureGlass()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureGlass()
    }

    override var selectedItem: UITabBarItem? { didSet { setNeedsLayout() } }

    private func configureGlass() {
        clipsToBounds = false
        isTranslucent = true
        isOpaque = false
        backgroundColor = .clear
        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        standardAppearance = appearance
        scrollEdgeAppearance = appearance
        addSubview(content)
        content.addSubview(glass)
        content.addSubview(searchGlass)
        let singleLongPress = UILongPressGestureRecognizer(target: self, action: #selector(openGlassSettings(_:)))
        singleLongPress.numberOfTouchesRequired = 1
        singleLongPress.minimumPressDuration = 0.55
        singleLongPress.delegate = self
        addGestureRecognizer(singleLongPress)
        let twoFingerLongPress = UILongPressGestureRecognizer(target: self, action: #selector(openGlassSettings(_:)))
        twoFingerLongPress.numberOfTouchesRequired = 2
        twoFingerLongPress.minimumPressDuration = 0.5
        twoFingerLongPress.delegate = self
        addGestureRecognizer(twoFingerLongPress)
        lensDrag.maximumNumberOfTouches = 1
        addGestureRecognizer(lensDrag)
        scrollFade.opacity = 0
        layer.insertSublayer(scrollFade, below: content.layer)
        selection.isUserInteractionEnabled = false
        selection.accessibilityElementsHidden = true
        glass.addSubview(selection)
        updateSelectionColor()
        for name in [SileoGlassTuning.parametersDidChange, UIAccessibility.reduceTransparencyStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(glassParametersDidChange), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(searchLayoutPreferenceChanged),
                                               name: Notification.Name(Self.separateSearchPreferenceKey), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(searchLayoutPreferenceChanged),
                                               name: Notification.Name(Self.hideTitlesPreferenceKey), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(searchLayoutPreferenceChanged),
                                               name: Notification.Name(Self.hideFeaturedTabPreferenceKey), object: nil)
        queueButton.glassRegion = .tabBar
        queueButton.usesGlassForeground = true
        queueButton.glassInsets = .init(top: 10, leading: 10, bottom: 10, trailing: 10)
        let queueSymbolConfig = UIImage.SymbolConfiguration(pointSize: 21, weight: .medium)
        queueButton.setImage(UIImage(systemName: "tray.full", withConfiguration: queueSymbolConfig), for: .normal)
        queueButton.setPreferredSymbolConfiguration(queueSymbolConfig, forImageIn: .normal)
        queueButton.addTarget(self, action: #selector(openQueue), for: .touchUpInside)
        queueButton.isHidden = true
        queueBadge.font = .systemFont(ofSize: 11, weight: .semibold)
        queueBadge.textAlignment = .center
        queueBadge.textColor = .white
        queueBadge.backgroundColor = .systemRed
        queueBadge.isOpaque = true
        queueBadge.layer.cornerRadius = 9
        queueBadge.clipsToBounds = true
        queueBadge.isUserInteractionEnabled = false
        queueBadge.isAccessibilityElement = false
        queueBadge.isHidden = true
    }

    func updateQueue(count: Int, status: String) {
        queueVisible = UIDevice.current.userInterfaceIdiom == .phone && count > 0
        queueBadge.text = count > 99 ? "99+" : String(count)
        queueButton.accessibilityLabel = String(localizationKey: "Queued_Package_Status")
        queueButton.accessibilityValue = status
        setNeedsLayout()
    }

    @objc private func openQueue() { onOpenQueue?() }
    @objc private func openGlassSettings(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        onOpenGlassSettings?()
    }
    @objc private func selectTab(_ sender: UIControl) { onSelectItem?(sender.tag) }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer is UILongPressGestureRecognizer && otherGestureRecognizer !== lensDrag {
            return true
        }
        return false
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === lensDrag else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        let velocity = lensDrag.velocity(in: glass)
        guard !content.isHidden, !selection.isHidden, abs(velocity.x) > abs(velocity.y) * 1.5 else { return false }
        let location = lensDrag.location(in: glass)
        let translation = lensDrag.translation(in: glass)
        let start = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
        return glass.bounds.contains(start)
    }

    @objc private func dragSelectionLens(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            lensDragStartCenterX = selection.layer.presentation()?.position.x ?? selection.center.x
            selection.layer.removeAnimation(forKey: "glass.selection")
            moveSelectionLens(to: lensDragStartCenterX + gesture.translation(in: glass).x)
            scaleSelectionLens(1.06, duration: 0.15)
        case .changed:
            guard draggedLensCenterX != nil else { return }
            moveSelectionLens(to: lensDragStartCenterX + gesture.translation(in: glass).x)
        case .ended, .cancelled, .failed:
            guard draggedLensCenterX != nil else { return }
            if gesture.state == .ended, let items = items {
                let releaseX = selection.center.x
                let candidates = itemViews.indices.filter { index in
                    items.indices.contains(index) && items[index].isEnabled &&
                        (searchGlass.isHidden || items[index] !== searchItem)
                }
                let nearest = candidates.min { lhs, rhs in
                    abs(itemViews[lhs].center.x - glass.frame.minX - releaseX) <
                        abs(itemViews[rhs].center.x - glass.frame.minX - releaseX)
                }
                if let nearest = nearest, items[nearest] !== selectedItem { onSelectItem?(nearest) }
            }
            draggedLensCenterX = nil
            scaleSelectionLens(1, duration: 0.22)
            settlesLensAfterDrag = true
            setNeedsLayout()
            layoutIfNeeded()
        default:
            break
        }
    }

    private func scaleSelectionLens(_ scale: CGFloat, duration: TimeInterval) {
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : duration,
                       delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            self.selection.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
    }

    private func moveSelectionLens(to centerX: CGFloat) {
        draggedLensCenterX = centerX
        let width = selection.bounds.width
        selection.center.x = lensOriginX(centeredAt: centerX, width: width) + width / 2
    }

    private func lensOriginX(centeredAt centerX: CGFloat, width: CGFloat) -> CGFloat {
        let minX = glass.bounds.minX + Self.itemInset
        let maxX = max(minX, glass.bounds.maxX - Self.itemInset - width)
        return min(maxX, max(minX, centerX - width / 2))
    }

    @objc private func searchLayoutPreferenceChanged() {
        draggedLensCenterX = nil
        settlesLensAfterDrag = false
        selection.transform = .identity
        selection.layer.removeAnimation(forKey: "glass.selection")
        setNeedsLayout()
    }

    func followGlassScrollView(in root: UIView?) {
        let scrollView = SileoGlass.primaryScrollView(in: root)
        if glassScrollView !== scrollView {
            glassScrollView = scrollView
            scrollObservations.removeAll()
            if let scrollView = scrollView {
                scrollObservations = [
                    scrollView.observe(\.contentOffset) { [weak self] _, _ in self?.updateScrollFade() },
                    scrollView.observe(\.contentSize) { [weak self] _, _ in self?.updateScrollFade() },
                    scrollView.observe(\.bounds) { [weak self] _, _ in self?.updateScrollFade() }
                ]
            }
        }
        updateScrollFade()
    }

    private func updateScrollFade() {
        let transparency = SileoGlassTuning.edgeFadeTransparency
        let distance: CGFloat
        if let scrollView = glassScrollView, let scrollWindow = scrollView.window, scrollWindow === window {
            if #available(iOS 26.0, *), SileoGlass.usesNativeGlass {
                let hideSystemEdge = transparency > 0.001
                if scrollView.bottomEdgeEffect.isHidden != hideSystemEdge {
                    scrollView.bottomEdgeEffect.isHidden = hideSystemEdge
                }
            }
            distance = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom
                - scrollView.bounds.height - scrollView.contentOffset.y
        } else {
            distance = 0
        }
        let scrollFactor = min(1, max(0, (distance - 0.5) / 16))
        let strength: CGFloat
        if SileoGlass.usesNativeGlass {
            strength = transparency > 0.001 ? (1 - transparency) : 0
        } else {
            strength = 1 - transparency
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scrollFade.opacity = Float(scrollFactor * strength)
        CATransaction.commit()
    }

    private func layoutScrollFade() {
        let color = traitCollection.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1) : .white
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scrollFade.frame = CGRect(x: bounds.minX, y: bounds.minY - 10,
                                  width: bounds.width, height: bounds.height + 10)
        scrollFade.colors = [0, 0.22, 0.58, 0.86].map { color.withAlphaComponent($0).cgColor }
        scrollFade.locations = [0, 0.26, 0.60, 1]
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Only the app-owned content is visible; the UITabBar still reserves its normal safe area.
        subviews.filter { subview in
            subview !== content && !(UIDevice.current.userInterfaceIdiom == .pad && subview.tag == WHITE_BLUR_TAG)
        }.forEach { $0.isHidden = true }
        content.frame = bounds
        layoutScrollFade()
        bringSubviewToFront(content)
        if UIDevice.current.userInterfaceIdiom == .pad,
           let popupToolbar = subviews.first(where: { $0.tag == WHITE_BLUR_TAG }) {
            bringSubviewToFront(popupToolbar)
        }
        guard let items = items, !items.isEmpty, bounds.width > 160, bounds.height >= 32 else {
            content.isHidden = true
            if let floatingContainer { layoutFloatingQueueButton(in: floatingContainer) }
            return
        }
        content.isHidden = false
        let safeBottom = min(safeAreaInsets.bottom, window?.safeAreaInsets.bottom ?? safeAreaInsets.bottom)
        let native = SileoGlass.usesNativeGlass
        let height = native ? min(60, max(44, bounds.height - 8)) : min(56, bounds.height - 2)
        let lift: CGFloat = safeBottom > 0 && bounds.height > 60 ? 3 : 0
        let y = native ? max(0, (bounds.height - height) / 2 - lift)
            : max(2, bounds.height - max(0, safeBottom - 8) - height)
        let margin: CGFloat = native ? 14 : 18
        let gap: CGFloat = native ? 8 : 10
        let diameter = height
        let separateSearchIndex = Self.showsSeparateSearch && items.count > 1
            ? items.firstIndex { $0 === searchItem } : nil
        let actionCount = separateSearchIndex == nil ? 0 : 1
        let mainCount = items.count - actionCount
        let itemInset = Self.itemInset
        let maxMainWidth = bounds.width - margin * 2 - CGFloat(actionCount) * (diameter + gap)
        let perItemTarget: CGFloat = mainCount <= 3 ? 90 : 84
        let mainWidth = min(CGFloat(mainCount) * perItemTarget + (native ? 16 : 2 * itemInset), maxMainWidth)
        let totalWidth = mainWidth + CGFloat(actionCount) * (diameter + gap)
        let x = (bounds.width - totalWidth) / 2
        glass.frame = CGRect(x: x, y: y, width: mainWidth, height: height)
        let selectionInset = Self.selectionInset
        let itemWidth = (mainWidth - 2 * itemInset) / CGFloat(mainCount)
        while itemViews.count > items.count { itemViews.removeLast().removeFromSuperview() }
        while itemViews.count < items.count {
            let item = GlassTabItemView()
            item.addTarget(self, action: #selector(selectTab(_:)), for: .touchUpInside)
            itemViews.append(item)
            content.addSubview(item)
        }
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        for (index, item) in items.enumerated() {
            let itemView = itemViews[index]
            itemView.tag = index
            let isSeparateSearch = index == separateSearchIndex
            itemView.hidesTitle = isSeparateSearch || Self.hidesTabTitles || itemWidth < 40
            if isSeparateSearch {
                itemView.frame = CGRect(x: glass.frame.maxX + gap, y: y + (height - diameter) / 2,
                                        width: diameter, height: diameter)
                searchGlass.frame = itemView.frame
            } else {
                let mainIndex = index - ((separateSearchIndex.map { index > $0 } == true) ? 1 : 0)
                let position = rtl ? mainCount - 1 - mainIndex : mainIndex
                itemView.frame = CGRect(x: x + itemInset + CGFloat(position) * itemWidth, y: y, width: itemWidth, height: height)
            }
            let title = item === searchItem ? String(localizationKey: "Search_Page") : item.title
            itemView.update(item: item, title: title, image: item.image, selected: item === selectedItem,
                            tint: tintColor, inactiveTint: SileoGlassTuning.foregroundColor)
        }
        searchGlass.isHidden = separateSearchIndex == nil
        if let floatingContainer { layoutFloatingQueueButton(in: floatingContainer) }
        guard let selected = selectedItem, let index = items.firstIndex(of: selected),
              index != separateSearchIndex else {
            selection.isHidden = true
            selection.transform = .identity
            draggedLensCenterX = nil
            settlesLensAfterDrag = false
            displayedItem = selectedItem
            return
        }
        let itemFrame = itemViews[index].convert(itemViews[index].bounds, to: glass)
        let lensWidth = max(0, min(glass.bounds.width - Self.itemInset * 2, itemFrame.width + 2))
        let lensCenterX = draggedLensCenterX ?? itemFrame.midX
        let target = CGRect(x: lensOriginX(centeredAt: lensCenterX, width: lensWidth),
                            y: itemFrame.minY + selectionInset, width: lensWidth,
                            height: max(0, itemFrame.height - selectionInset * 2))
        let hasActiveAnimation = selection.layer.animation(forKey: "glass.selection") != nil
        let oldPosition = (hasActiveAnimation ? selection.layer.presentation()?.position : nil) ?? selection.layer.position
        let duration = native ? 0.3 : 0.28
        let settlesDrag = settlesLensAfterDrag
        settlesLensAfterDrag = false
        let changedItem = displayedItem != nil && displayedItem !== selected
        let compatibleSize = abs(selection.bounds.width - target.width) < 1 &&
            abs(selection.bounds.height - target.height) < 1
        let animate = draggedLensCenterX == nil && (settlesDrag || changedItem) &&
            !selection.isHidden && compatibleSize &&
            abs(oldPosition.x - target.midX) > 0.5 && !UIAccessibility.isReduceMotionEnabled
        selection.bounds.size = target.size
        selection.center = CGPoint(x: target.midX, y: target.midY)
        selection.layer.cornerRadius = target.height / 2
        if #available(iOS 13.0, *) { selection.layer.cornerCurve = .circular }
        updateSelectionColor()
        selection.isHidden = false
        if animate {
            selection.layer.removeAnimation(forKey: "glass.selection")
            let motion: CABasicAnimation
            if settlesDrag {
                let spring = CASpringAnimation(keyPath: "position.x")
                spring.stiffness = 310
                spring.damping = 36
                spring.duration = spring.settlingDuration
                motion = spring
            } else {
                motion = CABasicAnimation(keyPath: "position.x")
                motion.duration = duration
                motion.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            }
            motion.fromValue = oldPosition.x
            motion.toValue = selection.center.x
            selection.layer.add(motion, forKey: "glass.selection")
        } else if draggedLensCenterX != nil || UIAccessibility.isReduceMotionEnabled {
            selection.layer.removeAnimation(forKey: "glass.selection")
        }
        displayedItem = selected
    }

    @objc private func glassParametersDidChange() {
        updateSelectionColor()
        updateScrollFade()
        setNeedsLayout()
    }

    @objc private func updateSelectionColor() {
        selection.backgroundColor = SileoGlassTuning.selectionColor(for: traitCollection)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateSelectionColor()
        layoutScrollFade()
    }

    func refreshGlassAppearance() {
        glass.refreshAppearance()
        searchGlass.refreshAppearance()
        queueButton.refreshGlass()
        layoutScrollFade()
        setNeedsLayout()
    }

    func layoutFloatingQueueButton(in view: UIView) {
        guard view !== self else {
            queueButton.isHidden = true
            queueBadge.isHidden = true
            return
        }
        floatingContainer = view
        if queueButton.superview !== view {
            queueButton.removeFromSuperview()
            view.addSubview(queueButton)
        }
        if queueBadge.superview !== view {
            queueBadge.removeFromSuperview()
            view.addSubview(queueBadge)
        }
        guard queueVisible, !queueEntryHidden, !content.isHidden,
              let searchIndex = items?.firstIndex(where: { $0 === searchItem }),
              itemViews.indices.contains(searchIndex) else {
            queueButton.isHidden = true
            queueBadge.isHidden = true
            return
        }
        let searchFrame = itemViews[searchIndex].convert(itemViews[searchIndex].bounds, to: view)
        let diameter = min(searchFrame.width, searchFrame.height)
        queueButton.translatesAutoresizingMaskIntoConstraints = true
        queueBadge.translatesAutoresizingMaskIntoConstraints = true
        let floatingFrame = CGRect(x: searchFrame.midX - diameter / 2,
                                   y: searchFrame.minY - diameter - 10,
                                   width: diameter, height: diameter)
        queueButton.frame = floatingFrame
        let badgeWidth = max(18, queueBadge.intrinsicContentSize.width + 8)
        queueBadge.frame = CGRect(x: floatingFrame.maxX - badgeWidth + 2,
                                  y: floatingFrame.minY - 2, width: badgeWidth, height: 18)
        queueButton.isHidden = false
        queueBadge.isHidden = false
        view.bringSubviewToFront(queueButton)
        view.bringSubviewToFront(queueBadge)
    }

    override var traitCollection: UITraitCollection {
        if UIDevice.current.userInterfaceIdiom == .phone ||
            (UIApplication.shared.statusBarOrientation.isLandscape && bounds.width >= 400) {
            return super.traitCollection
        }
        return UITraitCollection(traitsFrom: [super.traitCollection, UITraitCollection(horizontalSizeClass: .compact)])
    }
}

private final class GlassTabItemView: UIControl {
    var hidesTitle = false
    private let icon = UIImageView()
    private let title = UILabel()
    private let badge = UILabel()
    private let activity = UIActivityIndicatorView(style: .medium)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        icon.contentMode = .scaleAspectFit
        title.font = .systemFont(ofSize: 10, weight: .medium)
        title.textAlignment = .center
        title.adjustsFontSizeToFitWidth = true
        title.minimumScaleFactor = 0.8
        badge.font = .systemFont(ofSize: 11, weight: .medium)
        badge.textColor = .white
        badge.textAlignment = .center
        badge.layer.cornerRadius = 9
        badge.clipsToBounds = true
        activity.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        [icon, title, badge, activity].forEach { addSubview($0) }
    }

    required init?(coder: NSCoder) { fatalError("Created programmatically") }

    func update(item: UITabBarItem, title text: String?, image: UIImage?, selected: Bool,
                tint: UIColor, inactiveTint: UIColor) {
        let color = selected ? tint : inactiveTint
        let image = selected ? item.selectedImage ?? image : image
        icon.image = image?.renderingMode == .alwaysOriginal ? image : image?.withRenderingMode(.alwaysTemplate)
        icon.tintColor = color
        title.text = text
        title.isHidden = hidesTitle
        accessibilityLabel = text
        accessibilityValue = item.badgeValue
        accessibilityTraits = selected ? [.button, .selected] : .button
        isEnabled = item.isEnabled
        title.textColor = color
        alpha = 1
        icon.alpha = item.isEnabled ? 1 : 0.45
        title.alpha = item.isEnabled ? 1 : 0.45
        activity.alpha = item.isEnabled ? 1 : 0.45
        badge.text = item.badgeValue
        badge.alpha = 1
        badge.backgroundColor = (item.badgeColor ?? .systemRed).withAlphaComponent(1)
        badge.isHidden = item.badgeValue == nil || item.badgeValue == "…"
        activity.color = tint
        if item.badgeValue == "…" { activity.startAnimating() } else { activity.stopAnimating() }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let titleFontSize = SileoGlassTuning.tabTitleSize
        title.font = .systemFont(ofSize: titleFontSize, weight: .medium)
        let titleHeight = hidesTitle ? 0 : ceil(titleFontSize * 1.3)
        let titleGap: CGFloat = hidesTitle ? 0 : 2
        let preferredIconSize = SileoGlassTuning.tabIconSize
        let maxIconHeight = max(12, bounds.height - (hidesTitle ? 12 : titleHeight + titleGap + 8))
        let iconSize = max(0, min(preferredIconSize, maxIconHeight, bounds.width - 6))
        let totalHeight = iconSize + (hidesTitle ? 0 : titleGap + titleHeight)
        let top = (bounds.height - totalHeight) / 2
        icon.frame = CGRect(x: (bounds.width - iconSize) / 2, y: top, width: iconSize, height: iconSize)
        title.frame = CGRect(x: 2, y: icon.frame.maxY + titleGap, width: bounds.width - 4, height: titleHeight)
        let badgeWidth = max(18, badge.intrinsicContentSize.width + 8)
        badge.frame = CGRect(x: min(icon.frame.maxX - 5, bounds.width - badgeWidth), y: max(2, top - 4),
                             width: badgeWidth, height: 18)
        activity.center = CGPoint(x: icon.frame.maxX + 2, y: top + 4)
    }
}
