import UIKit

extension SileoGlass {
    static func navigationItem(customView: UIView) -> UIBarButtonItem {
        let view: UIView
        if usesNativeGlass, let button = customView as? SileoGlassButton {
            view = SileoNavigationButtonHost(button: button)
        } else {
            if customView.frame.size.width <= 0 || customView.frame.size.height <= 0 {
                let intrinsic = customView.intrinsicContentSize
                let fallback = navigationCapsuleHeight
                let width = intrinsic.width > 0 && intrinsic.width != UIView.noIntrinsicMetric ? intrinsic.width : fallback
                let height = intrinsic.height > 0 && intrinsic.height != UIView.noIntrinsicMetric ? intrinsic.height : fallback
                customView.frame.size = CGSize(width: width, height: height)
            }
            view = customView
        }
        let item = UIBarButtonItem(customView: view)
        if #available(iOS 26.0, *) {
            item.hidesSharedBackground = true
            item.sharesBackground = false
        }
        return item
    }

    static func navigationButton(in item: UIBarButtonItem?) -> SileoGlassButton? {
        let view = item?.customView
        return (view as? SileoGlassButton) ?? (view as? SileoNavigationButtonHost)?.button
    }
}

private final class SileoNavigationButtonHost: UIView {
    let button: SileoGlassButton

    init(button: SileoGlassButton) {
        self.button = button
        super.init(frame: .zero)
        button.usesNavigationBarSizing = true
        addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        frame.size = intrinsicContentSize
    }

    required init?(coder: NSCoder) { fatalError("Created programmatically") }

    override var intrinsicContentSize: CGSize { button.intrinsicContentSize }

    override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }
}

// A simulated image item owns its surface and content in one control, just like the plus/back buttons.
private final class SileoNavigationImageButton: SileoGlassButton {
    private weak var item: UIBarButtonItem?
    private var observations: [NSKeyValueObservation] = []

    init(item: UIBarButtonItem) {
        self.item = item
        super.init(frame: CGRect(origin: .zero, size: CGSize(width: SileoGlass.navigationCapsuleHeight,
                                                          height: SileoGlass.navigationCapsuleHeight)))
        usesNavigationBarSizing = true
        usesGlassForeground = true
        glassInsets = .init(top: 8, leading: 8, bottom: 8, trailing: 8)
        widthAnchor.constraint(equalToConstant: SileoGlass.navigationCapsuleHeight).isActive = true
        setPreferredSymbolConfiguration(.init(pointSize: 19, weight: .medium), forImageIn: .normal)
        addTarget(self, action: #selector(activate(_:event:)), for: .touchUpInside)
        observations = [
            item.observe(\.image) { [weak self] _, _ in self?.synchronize() },
            item.observe(\.isEnabled) { [weak self] _, _ in self?.synchronize() },
            item.observe(\.isSelected) { [weak self] _, _ in self?.synchronize() },
            item.observe(\.primaryAction) { [weak self] _, _ in self?.synchronize() },
            item.observe(\.menu) { [weak self] _, _ in self?.synchronize() },
            item.observe(\.tintColor) { [weak self] _, _ in self?.synchronize() }
        ]
        synchronize()
    }

    required init?(coder: NSCoder) { fatalError("Created programmatically") }

    func synchronize() {
        guard let item = item else { return }
        if image(for: .normal) !== item.image { setImage(item.image, for: .normal) }
        isEnabled = item.isEnabled && item.primaryAction?.attributes.contains(.disabled) != true
        isSelected = item.isSelected
        if menu !== item.menu { menu = item.menu }
        showsMenuAsPrimaryAction = item.primaryAction == nil && item.action == nil && item.menu != nil
        changesSelectionAsPrimaryAction = item.changesSelectionAsPrimaryAction
        if #available(iOS 16.0, *) { preferredMenuElementOrder = item.preferredMenuElementOrder }
        usesGlassForeground = item.tintColor == nil
        if let color = item.tintColor, tintColor != color { tintColor = color }
        accessibilityIdentifier = item.accessibilityIdentifier
        accessibilityLabel = item.accessibilityLabel ?? item.title
        accessibilityHint = item.accessibilityHint
        accessibilityValue = item.accessibilityValue
    }

    @objc private func activate(_ sender: UIButton, event: UIEvent?) {
        guard let item = item, isEnabled else { return }
        if item.changesSelectionAsPrimaryAction { item.isSelected = isSelected }
        if let action = item.primaryAction {
            // UIControl dispatches UIAction through the public API with this control as sender.
            sendAction(action)
        } else if let action = item.action {
            UIApplication.shared.sendAction(action, to: item.target, from: item, for: event)
        }
    }
}

final class SileoNavigationBar: UINavigationBar {
    private let leadingGlass = SileoGlassView(region: .navigation)
    private let trailingGlass = SileoGlassView(region: .navigation)
    private let wash = CAGradientLayer()
    private weak var glassScrollView: UIScrollView?
    private var scrollObservations: [NSKeyValueObservation] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        prepareGlass()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        prepareGlass()
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        prepareGlass()
    }

    private func prepareGlass() {
        wash.opacity = 0
        layer.insertSublayer(wash, at: 0)
        NotificationCenter.default.addObserver(self, selector: #selector(edgeFadeParametersChanged),
                                               name: SileoGlassTuning.parametersDidChange, object: nil)
        guard !SileoGlass.usesNativeGlass else { return }
        clipsToBounds = false
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        standardAppearance = appearance
        compactAppearance = appearance
        scrollEdgeAppearance = appearance
        compactScrollEdgeAppearance = appearance
        isTranslucent = true
        insertSubview(leadingGlass, at: 0)
        insertSubview(trailingGlass, at: 0)
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: SileoGlassTuning.parametersDidChange, object: nil)
    }

    @objc private func edgeFadeParametersChanged() {
        updateScrollFade()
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
        var distance: CGFloat = 0
        if let scrollView = glassScrollView, let scrollWindow = scrollView.window, scrollWindow === window {
            if #available(iOS 26.0, *), SileoGlass.usesNativeGlass {
                let hideSystemEdge = transparency > 0.001
                if scrollView.topEdgeEffect.isHidden != hideSystemEdge {
                    scrollView.topEdgeEffect.isHidden = hideSystemEdge
                }
            }
            if scrollView.refreshControl?.isRefreshing == true {
                distance = 0
            } else {
                distance = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
            }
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
        wash.opacity = Float(scrollFactor * strength)
        CATransaction.commit()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let hit = super.hitTest(point, with: event) {
            return hit
        }
        guard !isHidden, isUserInteractionEnabled, alpha > 0.01 else { return nil }
        let items = (topItem?.leftBarButtonItems ?? []) + (topItem?.rightBarButtonItems ?? [])
        for item in items {
            guard let customView = item.customView, !customView.isHidden, customView.alpha > 0.01,
                  customView.isDescendant(of: self) else { continue }
            let local = convert(point, to: customView)
            if customView.point(inside: local, with: event) {
                return customView.hitTest(local, with: event) ?? customView
            }
        }
        return nil
    }

    override func layoutSubviews() {
        if !SileoGlass.usesNativeGlass {
            let items = (topItem?.leftBarButtonItems ?? []) + (topItem?.rightBarButtonItems ?? [])
            for item in items {
                if let button = item.customView as? SileoNavigationImageButton {
                    button.synchronize()
                } else if item.customView == nil, item.image != nil {
                    item.customView = SileoNavigationImageButton(item: item)
                }
            }
        }
        super.layoutSubviews()
        let expandingSearch = topItem?.rightBarButtonItem?.customView as? SileoExpandingSearchView
        expandingSearch?.layoutExpandedSearch(in: self)
        (topItem?.searchController as? SileoSearchController)?.styleSearchBar()
        let washColor: UIColor = traitCollection.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1) : .white
        let top = window?.safeAreaInsets.top ?? 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.insertSublayer(wash, at: 0)
        wash.frame = CGRect(x: 0, y: -top, width: bounds.width, height: bounds.height + top + 12)
        wash.colors = [0.86, 0.58, 0.22, 0].map { washColor.withAlphaComponent($0).cgColor }
        wash.locations = [0, 0.40, 0.74, 1]
        CATransaction.commit()
        updateScrollFade()
        guard !SileoGlass.usesNativeGlass else {
            SileoApplyGlassOptics(layer)
            return
        }

        // Decorate UIKit's existing action groups without replacing back buttons or hit targets.
        let customViews = ((topItem?.leftBarButtonItems ?? []) + (topItem?.rightBarButtonItems ?? []))
            .compactMap(\.customView)
        for hosted in customViews + [topItem?.titleView].compactMap({ $0 }) {
            var current: UIView? = hosted
            while let view = current {
                if view.clipsToBounds { view.clipsToBounds = false }
                if view === self { break }
                current = view.superview
            }
        }
        func actionFrames(in view: UIView) -> [CGRect] {
            guard !view.isHidden, view.alpha > 0.01, !(view is SileoGlassView),
                  !(view is UISearchBar), !(view is SileoGlassButton), !(view is SileoExpandingSearchView), !(view is UITextField),
                  view !== expandingSearch?.overlay, view !== topItem?.titleView,
                  !customViews.contains(where: { $0 === view }) else { return [] }
            let name = String(describing: type(of: view))
            guard !name.hasSuffix("NavigationBarTitleControl") else { return [] }
            // UIKit's action containers are not always UIButton subclasses.
            if name.hasSuffix("ButtonBarButton") {
                if customViews.contains(where: { $0.isDescendant(of: view) }) { return [] }
                return [view.convert(view.bounds, to: self)]
            }
            if let button = view as? UIButton {
                return [button.convert(button.bounds, to: self)]
            }
            return view.subviews.flatMap { actionFrames(in: $0) }
        }
        let actionRow = CGRect(x: 0, y: 0, width: bounds.width,
                               height: min(SileoGlass.navigationCapsuleHeight, bounds.height))
        let frames = subviews.flatMap { actionFrames(in: $0) }
            .filter { !$0.isEmpty && $0.height <= 52 && $0.width < bounds.width / 2 && $0.intersects(actionRow) }
        for (plate, left) in [(leadingGlass, true), (trailingGlass, false)] {
            let group = frames.filter { ($0.midX < bounds.midX) == left }
            guard let first = group.first else { plate.isHidden = true; continue }
            let union = group.dropFirst().reduce(first) { $0.union($1) }
            let height = SileoGlass.navigationCapsuleHeight
            let width = min(bounds.width - 8, union.width + 12)
            plate.frame = CGRect(x: max(4, min(bounds.width - 4 - width, union.minX - 6)),
                                 y: max(0, min(actionRow.maxY - height, union.midY - height / 2)), width: width, height: height)
            plate.isHidden = false
            sendSubviewToBack(plate)
        }
    }

    static func makeBackButton(target: Any?, action: Selector) -> UIBarButtonItem {
        let size = SileoGlass.navigationCapsuleHeight
        let button = SileoGlassButton(frame: CGRect(x: 0, y: 0, width: size, height: size))
        button.usesGlassForeground = true
        button.usesNavigationBarSizing = true
        button.glassInsets = .init(top: 8, leading: 8, bottom: 8, trailing: 8)
        button.setImage(UIImage(systemName: "chevron.backward"), for: .normal)
        button.setPreferredSymbolConfiguration(.init(pointSize: 17, weight: .semibold), forImageIn: .normal)
        button.accessibilityLabel = String(localizationKey: "Back")
        button.accessibilityIgnoresInvertColors = true
        button.widthAnchor.constraint(equalToConstant: size).isActive = true
        button.addTarget(target, action: action, for: .touchUpInside)
        return SileoGlass.navigationItem(customView: button)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsLayout()
    }
}

final class SileoSearchController: UISearchController {
    private weak var systemCancelButton: UIButton?
    private var cancelButton: SileoGlassButton?

    private func makeCancelButton() -> SileoGlassButton {
        let size = SileoGlass.navigationCapsuleHeight
        let button = SileoGlassButton(frame: CGRect(x: 0, y: 0, width: size, height: size))
        button.glassRegion = .search
        button.usesGlassForeground = true
        button.glassInsets = .init(top: 8, leading: 8, bottom: 8, trailing: 8)
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        button.setImage(UIImage(systemName: "xmark", withConfiguration: symbolConfig), for: .normal)
        button.setPreferredSymbolConfiguration(symbolConfig, forImageIn: .normal)
        button.accessibilityLabel = String(localizationKey: "Cancel")
        button.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        button.addTarget(self, action: #selector(cancelSearch), for: .touchUpInside)
        return button
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(refreshSearchForeground),
                                               name: SileoGlassTuning.parametersDidChange, object: nil)
        styleSearchBar()
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: SileoGlassTuning.parametersDidChange, object: nil)
    }

    @objc private func refreshSearchForeground() {
        searchBar.searchTextField.leftView?.tintColor = SileoGlassTuning.foregroundColor
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        styleSearchBar()
    }

    func styleSearchBar() {
        let field = searchBar.searchTextField
        if SileoGlass.usesNativeGlass {
            SileoApplyGlassOptics(searchBar.layer)
        } else {
            var current: UIView? = field
            while let view = current {
                if view.clipsToBounds { view.clipsToBounds = false }
                if view === searchBar { break }
                current = view.superview
            }
            if !field.subviews.contains(where: { $0 is SileoGlassView }) {
                let clearImage = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
                searchBar.backgroundImage = clearImage
                searchBar.setSearchFieldBackgroundImage(clearImage, for: .normal)
                field.borderStyle = .none
                field.background = nil
                field.backgroundColor = .clear
                field.clipsToBounds = false
            }
            SileoGlass.surface(in: field, region: .search)
        }
        field.leftView?.tintColor = SileoGlassTuning.foregroundColor
        updateCancelButton()
    }

    private func updateCancelButton() {
        let field = searchBar.searchTextField
        func textButton(in view: UIView) -> UIButton? {
            guard view !== field, !(view is SileoGlassButton), !view.isHidden else { return nil }
            if let button = view as? UIButton, let title = button.currentTitle, !title.isEmpty,
               button.bounds.width > 0 {
                return button
            }
            return view.subviews.lazy.compactMap { textButton(in: $0) }.first
        }

        guard let original = textButton(in: searchBar) else {
            if systemCancelButton?.window == nil {
                clearCancelButton()
            }
            return
        }
        let size = field.bounds.height > 20 ? round(field.bounds.height) : SileoGlass.navigationCapsuleHeight
        let fieldMidYInOriginal = original.convert(CGPoint(x: 0, y: field.bounds.midY), from: field).y
        let targetFrame = CGRect(x: round((original.bounds.width - size) / 2),
                                 y: round(fieldMidYInOriginal - size / 2),
                                 width: size, height: size)
        if systemCancelButton !== original || cancelButton?.superview !== original {
            clearCancelButton()
            let cancelButton = makeCancelButton()
            self.cancelButton = cancelButton
            systemCancelButton = original
            original.clipsToBounds = false
            var wrapper: UIView? = original.superview
            while let view = wrapper {
                if view.clipsToBounds { view.clipsToBounds = false }
                if view === searchBar { break }
                wrapper = view.superview
            }
            original.setTitleColor(.clear, for: .normal)
            original.setTitleColor(.clear, for: .highlighted)
            original.setTitleColor(.clear, for: .disabled)
            // Host directly inside UIKit's cancel button so it inherits the exact native slide-in/out transition.
            cancelButton.frame = targetFrame
            original.addSubview(cancelButton)
        } else if let cancelButton = cancelButton, cancelButton.frame != targetFrame {
            cancelButton.frame = targetFrame
        }
        if let cancelButton = cancelButton, let fieldSuperview = field.superview {
            let cancelRect = fieldSuperview.convert(cancelButton.bounds, from: cancelButton)
            let rtl = searchBar.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let minGap: CGFloat = 8
            if !rtl {
                let maxFieldRight = cancelRect.minX - minGap
                if field.frame.maxX > maxFieldRight, maxFieldRight > field.frame.minX + 80 {
                    var adjusted = field.frame
                    adjusted.size.width = maxFieldRight - adjusted.minX
                    field.frame = adjusted
                }
            } else {
                let minFieldLeft = cancelRect.maxX + minGap
                if field.frame.minX < minFieldLeft, field.frame.maxX > minFieldLeft + 80 {
                    var adjusted = field.frame
                    let delta = minFieldLeft - adjusted.minX
                    adjusted.origin.x = minFieldLeft
                    adjusted.size.width -= delta
                    field.frame = adjusted
                }
            }
        }
        original.titleLabel?.alpha = 0
        original.isAccessibilityElement = false
    }

    private func clearCancelButton() {
        systemCancelButton = nil
        cancelButton?.removeFromSuperview()
        cancelButton = nil
    }

    @objc private func cancelSearch() {
        searchBar.text = nil
        searchBar.delegate?.searchBarCancelButtonClicked?(searchBar)
        searchBar.searchTextField.resignFirstResponder()
        isActive = false
    }
}

final class SileoGlassTitleView: UIView {
    private static let capsuleHeight = SileoGlass.navigationCapsuleHeight
    private static let minimumCapsuleWidth: CGFloat = 112
    private let glass = SileoGlassView(region: .navigation)
    private let label = UILabel()

    init(title: String, font: UIFont = .systemFont(ofSize: 17, weight: .semibold)) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        if !SileoGlass.usesNativeGlass { clipsToBounds = false }
        label.text = title
        label.font = font
        label.textColor = SileoGlassTuning.foregroundColor
        label.textAlignment = .center
        addSubview(glass)
        addSubview(label)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshForegroundColor),
                                               name: SileoGlassTuning.parametersDidChange, object: nil)
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .header
        heightAnchor.constraint(equalToConstant: Self.capsuleHeight).isActive = true
        frame.size = intrinsicContentSize
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: SileoGlassTuning.parametersDidChange, object: nil)
    }

    @objc private func refreshForegroundColor() {
        label.textColor = SileoGlassTuning.foregroundColor
    }

    required init?(coder: NSCoder) { fatalError("Created programmatically") }

    override var intrinsicContentSize: CGSize {
        CGSize(width: max(Self.minimumCapsuleWidth, label.intrinsicContentSize.width + 28),
               height: Self.capsuleHeight)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        glass.frame = bounds
        label.frame = bounds.insetBy(dx: 14, dy: 6)
    }
}

/// Keeps the existing search backend while removing the second navigation row.
final class SileoExpandingSearchView: UIView, UITextFieldDelegate {
    private static let buttonSize = SileoGlass.navigationCapsuleHeight
    // Keep a fixed-size bar item so UIKit never overflows search into its More menu.
    let overlay = UIView()
    private let glass = SileoGlassView(region: .search)
    private let field = UITextField()
    private let action = SileoGlassButton()
    private var transition = 0
    private var isCollapsing = false
    private var collapsedTargetFrame: CGRect?
    var onTextChanged: ((String) -> Void)?
    var onSearch: (() -> Void)?
    var onExpansionChanged: ((Bool) -> Void)?
    private var isExpanded = false
    var isSearchFocused: Bool { field.isFirstResponder }

    init(placeholder: String) {
        let size = Self.buttonSize
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        translatesAutoresizingMaskIntoConstraints = false
        if !SileoGlass.usesNativeGlass {
            clipsToBounds = false
            overlay.clipsToBounds = false
        }
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size),
            heightAnchor.constraint(equalToConstant: size)
        ])
        addSubview(overlay)
        overlay.addSubview(glass)
        field.placeholder = placeholder
        field.font = .systemFont(ofSize: 15)
        field.textColor = .label
        field.returnKeyType = .search
        field.clearButtonMode = .whileEditing
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.delegate = self
        field.isHidden = true
        field.alpha = 0
        field.addTarget(self, action: #selector(textChanged), for: .editingChanged)
        overlay.addSubview(field)
        action.glassRegion = .search
        action.usesGlassForeground = true
        action.glassInsets = .init(top: 8, leading: 8, bottom: 8, trailing: 8)
        action.setPreferredSymbolConfiguration(.init(pointSize: 18, weight: .medium), forImageIn: .normal)
        action.addTarget(self, action: #selector(toggleSearch), for: .touchUpInside)
        overlay.addSubview(action)
        updateAction()
    }

    required init?(coder: NSCoder) { fatalError("Created programmatically") }

    override var intrinsicContentSize: CGSize { CGSize(width: Self.buttonSize, height: Self.buttonSize) }

    override func layoutSubviews() {
        super.layoutSubviews()
        if overlay.superview === self { layoutOverlay(in: bounds) }
    }

    private func layoutOverlay(in frame: CGRect, fromRight: Bool = true) {
        let size = Self.buttonSize
        overlay.frame = frame
        let diameter = min(size, frame.height, frame.width)
        let width = frame.width
        let gap: CGFloat = 8
        action.frame = CGRect(x: fromRight ? width - diameter : 0, y: (frame.height - diameter) / 2,
                              width: diameter, height: diameter)
        let fieldWidth = max(0, width - diameter - gap)
        glass.isHidden = fieldWidth == 0
        glass.frame = CGRect(x: fromRight ? 0 : diameter + gap, y: 0, width: fieldWidth, height: frame.height)
        field.frame = glass.frame.insetBy(dx: min(14, fieldWidth / 2), dy: 0)
    }

    private func layoutOverlay(in bar: UINavigationBar, expanded: Bool) {
        let anchor = convert(bounds, to: bar)
        let fromRight = anchor.midX >= bar.bounds.midX
        var target = anchor
        if expanded {
            let leadingButton = bar.topItem?.leftBarButtonItem?.customView
            let side = fromRight ? bar.bounds.minX + bar.safeAreaInsets.left : bar.bounds.maxX - bar.safeAreaInsets.right
            let oppositeEdge: CGFloat
            if let button = leadingButton, button.isDescendant(of: bar) {
                let frame = button.convert(button.bounds, to: bar)
                oppositeEdge = fromRight ? frame.maxX + 12 : frame.minX - 12
            } else {
                let leadingInset: CGFloat = (bar.items?.count ?? 0) > 1 ? 64 : 16
                oppositeEdge = fromRight ? side + leadingInset : side - leadingInset
            }
            if fromRight {
                target.origin.x = min(anchor.minX, oppositeEdge)
                target.size.width = anchor.maxX - target.minX
            } else {
                target.size.width = max(anchor.width, oppositeEdge - anchor.minX)
            }
        }
        layoutOverlay(in: target, fromRight: fromRight)
    }

    func layoutExpandedSearch(in bar: UINavigationBar) {
        guard overlay.superview === bar, isDescendant(of: bar) else { return }
        if isExpanded {
            layoutOverlay(in: bar, expanded: true)
        } else if isCollapsing {
            let currentTarget = convert(bounds, to: bar)
            if currentTarget != collapsedTargetFrame {
                closeSearch()
                return
            }
        }
        bar.bringSubviewToFront(overlay)
    }

    private func updateAction() {
        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        action.setImage(UIImage(systemName: isExpanded ? "xmark" : "magnifyingglass", withConfiguration: symbolConfig), for: .normal)
        action.accessibilityLabel = String(localizationKey: isExpanded ? "Cancel" : "Search_Page")
    }

    @objc private func toggleSearch() {
        if isExpanded {
            closeSearch(animated: true)
            return
        }
        var ancestor = superview
        while let view = ancestor, !(view is UINavigationBar) { ancestor = view.superview }
        guard let bar = ancestor as? UINavigationBar, bar.topItem?.rightBarButtonItem?.customView === self else { return }
        bar.layoutIfNeeded()
        if overlay.superview !== bar {
            overlay.frame = convert(bounds, to: bar)
            bar.addSubview(overlay)
        }
        bar.bringSubviewToFront(overlay)

        isExpanded = true
        transition += 1
        let current = transition
        field.isHidden = false
        updateAction()
        animateSearch {
            self.layoutOverlay(in: bar, expanded: true)
            self.field.alpha = 1
        } completion: {
            guard self.transition == current, self.window != nil else { return }
            self.field.becomeFirstResponder()
        }
        onExpansionChanged?(true)
    }

    func closeSearch(animated: Bool = false) {
        guard isExpanded || overlay.superview !== self else { return }
        isExpanded = false
        transition += 1
        let current = transition
        field.resignFirstResponder()
        if !(field.text ?? "").isEmpty {
            field.text = ""
            onTextChanged?("")
        }
        updateAction()
        let navigationBar = overlay.superview as? UINavigationBar
        isCollapsing = animated && navigationBar != nil
        collapsedTargetFrame = navigationBar.map { convert(bounds, to: $0) }

        let finish = {
            guard self.transition == current else { return }
            self.isCollapsing = false
            self.collapsedTargetFrame = nil
            self.field.isHidden = true
            self.field.alpha = 0
            self.addSubview(self.overlay)
            self.layoutOverlay(in: self.bounds)
            self.onExpansionChanged?(false)
        }
        if animated, let bar = overlay.superview as? UINavigationBar, isDescendant(of: bar) {
            animateSearch {
                self.layoutOverlay(in: bar, expanded: false)
                self.field.alpha = 0
            } completion: { finish() }
        } else {
            // Finish immediately on navigation, even if a close animation is in flight.
            [overlay, glass, field, action].forEach { $0.layer.removeAllAnimations() }
            finish()
        }
    }

    private func animateSearch(_ animations: @escaping () -> Void, completion: @escaping () -> Void) {
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.28,
                       delay: 0, options: [.beginFromCurrentState, .curveEaseInOut, .allowUserInteraction],
                       animations: animations, completion: { _ in completion() })
    }

    @objc private func textChanged() { onTextChanged?(field.text ?? "") }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        onSearch?()
        textField.resignFirstResponder()
        return true
    }

    @objc func resignSearch() { field.resignFirstResponder() }
}
