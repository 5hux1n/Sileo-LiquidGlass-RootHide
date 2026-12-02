import UIKit

enum SileoGlass {
    static let navigationCapsuleHeight: CGFloat = 44

    static var usesNativeGlass: Bool {
#if targetEnvironment(simulator) && SILEO_FORCE_SIMULATED_GLASS
        return false
#else
        if #available(iOS 26.0, *) { return true }
        return false
#endif
    }

    @discardableResult
    static func surface(in host: UIView, insets: UIEdgeInsets = .zero, radius: CGFloat? = nil,
                        region: SileoGlassRegion = .content) -> SileoGlassView {
        let glass: SileoGlassView
        if let existing = host.subviews.first(where: { $0 is SileoGlassView }) as? SileoGlassView {
            glass = existing
            glass.region = region
        } else {
            glass = SileoGlassView(region: region)
            glass.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            host.insertSubview(glass, at: 0)
        }
        if !usesNativeGlass, radius != 0 {
            host.clipsToBounds = false
        }
        glass.cornerRadius = radius
        let width = host.bounds.width - insets.left - insets.right
        let height = host.bounds.height - insets.top - insets.bottom
        glass.frame = CGRect(x: host.bounds.minX + insets.left, y: host.bounds.minY + insets.top,
                             width: max(0, width), height: max(0, height))
        glass.isHidden = width <= 0 || height <= 0
        host.sendSubviewToBack(glass)
        return glass
    }

    static func primaryScrollView(in root: UIView?) -> UIScrollView? {
        guard let root = root else { return nil }
        func collect(in view: UIView) -> [UIScrollView] {
            guard !view.isHidden, view.alpha > 0.01 else { return [] }
            if let scrollView = view as? UIScrollView {
                if let collectionView = scrollView as? UICollectionView,
                   let flow = collectionView.collectionViewLayout as? UICollectionViewFlowLayout,
                   flow.scrollDirection == .horizontal {
                    return []
                }
                let horizontalOnly = scrollView.contentSize.width > scrollView.bounds.width + 1 &&
                    scrollView.contentSize.height <= scrollView.bounds.height + 1 &&
                    !scrollView.alwaysBounceVertical
                if horizontalOnly { return [] }
                return [scrollView]
            }
            return view.subviews.flatMap { collect(in: $0) }
        }
        return collect(in: root)
            .filter { $0.bounds.height > 60 && $0.bounds.width > 80 }
            .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    static func style(toolbar: UIToolbar) {
        let appearance = UIToolbarAppearance()
        appearance.configureWithTransparentBackground()
        toolbar.standardAppearance = appearance
        toolbar.compactAppearance = appearance
        toolbar.scrollEdgeAppearance = appearance
        toolbar.compactScrollEdgeAppearance = appearance
        toolbar.isTranslucent = true
        toolbar.clipsToBounds = false
        toolbar.backgroundColor = .clear
        surface(in: toolbar, insets: UIEdgeInsets(top: 2, left: 8, bottom: 2, right: 8), radius: 18)
    }
}

enum SileoGlassRegion: String, CaseIterable {
    case navigation, tabBar, search, packageDetails, downloadQueue, content

    var title: String {
        switch self {
        case .navigation: return String(localizationKey: "Glass_Region_Navigation")
        case .tabBar: return String(localizationKey: "Glass_Region_Tab_Bar")
        case .search: return String(localizationKey: "Glass_Region_Search")
        case .packageDetails: return String(localizationKey: "Glass_Region_Package_Details")
        case .downloadQueue: return String(localizationKey: "Glass_Region_Download_Queue")
        case .content: return String(localizationKey: "Glass_Region_Content")
        }
    }
}

enum SileoGlassParameter {
    case blurStrength
    case opacity(SileoGlassRegion)

    var key: String {
        switch self {
        case .blurStrength: return "SileoGlassBlurStrength"
        case let .opacity(region): return "SileoGlassFill." + region.rawValue
        }
    }

    var title: String {
        switch self {
        case .blurStrength: return String(localizationKey: "Blur Strength")
        case let .opacity(region): return region.title
        }
    }

    var footer: String {
        switch self {
        case .blurStrength: return String(localizationKey: "Glass_Blur_Explanation")
        case .opacity: return String(localizationKey: "Glass_Opacity_Explanation")
        }
    }
}

enum SileoGlassForegroundMode: String, CaseIterable {
    case light, dark

    var key: String { "SileoGlassForegroundColor." + rawValue }

    var title: String {
        switch self {
        case .light: return String(localizationKey: "Glass_Foreground_Light")
        case .dark: return String(localizationKey: "Glass_Foreground_Dark")
        }
    }

    var defaultTraitCollection: UITraitCollection {
        UITraitCollection(userInterfaceStyle: self == .dark ? .dark : .light)
    }
}

enum SileoGlassTuning {
    static let parametersDidChange = Notification.Name("SileoGlassParametersDidChange")
    private static let legacyTransparencyKey = "SileoGlassTransparency"
    private static let tabIconSizeKey = "SileoGlassTabIconSize"
    private static let tabTitleSizeKey = "SileoGlassTabTitleSize"
    private static let edgeFadeTransparencyKey = "SileoGlassEdgeFadeTransparency"

    static var edgeFadeTransparency: CGFloat {
        storedValue(forKey: edgeFadeTransparencyKey) ?? 0
    }

    static func saveEdgeFadeTransparency(_ transparency: CGFloat) {
        UserDefaults.standard.set(Double(min(1, max(0, transparency))), forKey: edgeFadeTransparencyKey)
        NotificationCenter.default.post(name: parametersDidChange, object: nil)
    }

    static var tabIconSize: CGFloat {
        guard let number = UserDefaults.standard.object(forKey: tabIconSizeKey) as? NSNumber else { return 22 }
        let value = CGFloat(number.doubleValue)
        return value.isFinite ? min(32, max(16, round(value))) : 22
    }

    static func saveTabIconSize(_ size: CGFloat) {
        let clamped = min(32, max(16, round(size)))
        UserDefaults.standard.set(Double(clamped), forKey: tabIconSizeKey)
        NotificationCenter.default.post(name: parametersDidChange, object: nil)
    }

    static var tabTitleSize: CGFloat {
        guard let number = UserDefaults.standard.object(forKey: tabTitleSizeKey) as? NSNumber else { return 10 }
        let value = CGFloat(number.doubleValue)
        return value.isFinite ? min(14, max(8, round(value * 2) / 2)) : 10
    }

    static func saveTabTitleSize(_ size: CGFloat) {
        let clamped = min(14, max(8, round(size * 2) / 2))
        UserDefaults.standard.set(Double(clamped), forKey: tabTitleSizeKey)
        NotificationCenter.default.post(name: parametersDidChange, object: nil)
    }

    static let foregroundColor: UIColor = UIColor { traits in
        let mode: SileoGlassForegroundMode = traits.userInterfaceStyle == .dark ? .dark : .light
        if let custom = customForegroundColor(for: mode) {
            return custom
        }
        return UIColor.secondaryLabel.resolvedColor(with: traits)
    }

    static func customForegroundColor(for mode: SileoGlassForegroundMode) -> UIColor? {
        guard let components = UserDefaults.standard.array(forKey: mode.key) as? [NSNumber],
              components.count == 4 else { return nil }
        return UIColor(
            red: CGFloat(components[0].doubleValue),
            green: CGFloat(components[1].doubleValue),
            blue: CGFloat(components[2].doubleValue),
            alpha: CGFloat(components[3].doubleValue)
        )
    }

    static func saveForegroundColor(_ color: UIColor?, for mode: SileoGlassForegroundMode) {
        if let color = color {
            let resolved = color.resolvedColor(with: mode.defaultTraitCollection)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            if !resolved.getRed(&r, green: &g, blue: &b, alpha: &a) {
                var w: CGFloat = 0
                resolved.getWhite(&w, alpha: &a)
                r = w; g = w; b = w
            }
            UserDefaults.standard.set([Double(r), Double(g), Double(b), Double(a)], forKey: mode.key)
        } else {
            UserDefaults.standard.removeObject(forKey: mode.key)
        }
        NotificationCenter.default.post(name: parametersDidChange, object: nil)
    }

    static func hexString(for color: UIColor, mode: SileoGlassForegroundMode) -> String {
        let resolved = color.resolvedColor(with: mode.defaultTraitCollection)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        if !resolved.getRed(&r, green: &g, blue: &b, alpha: &a) {
            var w: CGFloat = 0
            resolved.getWhite(&w, alpha: &a)
            r = w; g = w; b = w
        }
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }

    static func batchTransparencyDisplayValue() -> CGFloat {
        let values = SileoGlassRegion.allCases.map { displayValue(for: .opacity($0)) }
        guard !values.isEmpty else { return 1 }
        return values.reduce(0, +) / CGFloat(values.count)
    }

    static func saveBatchTransparencyDisplayValue(_ display: CGFloat) {
        let opacity = Double(1 - min(1, max(0, display)))
        let defaults = UserDefaults.standard
        for region in SileoGlassRegion.allCases {
            defaults.set(opacity, forKey: SileoGlassParameter.opacity(region).key)
        }
        NotificationCenter.default.post(name: parametersDidChange, object: nil)
    }

    private static func storedValue(forKey key: String) -> CGFloat? {
        guard let number = UserDefaults.standard.object(forKey: key) as? NSNumber else { return nil }
        let value = CGFloat(number.doubleValue)
        guard value.isFinite else { return nil }
        return min(1, max(0, value))
    }

    static func value(for parameter: SileoGlassParameter) -> CGFloat {
        if let value = storedValue(forKey: parameter.key) { return value }
        switch parameter {
        case .blurStrength: return 0.6
        case .opacity:
            // Carry forward the old neutral fill until this region is edited or reset, snapped to 10% steps.
            return storedValue(forKey: legacyTransparencyKey).map { round((1 - $0) * 6) / 10 } ?? 0
        }
    }

    static var blurFraction: CGFloat { value(for: .blurStrength) }

    static func selectionColor(for traits: UITraitCollection) -> UIColor {
        let dark = traits.userInterfaceStyle == .dark
        let alpha: CGFloat
        if SileoGlass.usesNativeGlass {
            alpha = dark ? 0.24 : 0.07
        } else {
            alpha = dark ? 0.16 : 0.08
        }
        return UIColor(white: dark ? 1 : 0, alpha: alpha)
    }

    static func displayValue(for parameter: SileoGlassParameter) -> CGFloat {
        let raw = value(for: parameter)
        switch parameter {
        case .blurStrength: return raw
        case .opacity: return 1 - raw
        }
    }

    static func saveDisplayValue(_ display: CGFloat, for parameter: SileoGlassParameter) {
        let clamped = min(1, max(0, display))
        switch parameter {
        case .blurStrength: save(clamped, for: parameter)
        case .opacity: save(1 - clamped, for: parameter)
        }
    }

    static func save(_ value: CGFloat, for parameter: SileoGlassParameter) {
        UserDefaults.standard.set(Double(min(1, max(0, value))), forKey: parameter.key)
        NotificationCenter.default.post(name: parametersDidChange, object: nil)
    }

    static func formatted(_ value: CGFloat) -> String {
        String(format: "%.0f%%", value * 100)
    }

    static func reset() {
        let defaults = UserDefaults.standard
        for region in SileoGlassRegion.allCases {
            defaults.removeObject(forKey: SileoGlassParameter.opacity(region).key)
        }
        defaults.removeObject(forKey: SileoGlassParameter.blurStrength.key)
        defaults.removeObject(forKey: legacyTransparencyKey)
        defaults.removeObject(forKey: tabIconSizeKey)
        defaults.removeObject(forKey: tabTitleSizeKey)
        defaults.removeObject(forKey: edgeFadeTransparencyKey)
        for mode in SileoGlassForegroundMode.allCases {
            defaults.removeObject(forKey: mode.key)
        }
        NotificationCenter.default.post(name: parametersDidChange, object: nil)
    }
}

private final class SileoGlassSliderCell: UITableViewCell {
    enum Mode {
        case parameter(SileoGlassParameter)
        case batchTransparency
        case tabIconSize
        case tabTitleSize
        case edgeFadeTransparency
    }

    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let slider = UISlider()
    private var mode: Mode?
    var onBatchChanged: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        titleLabel.font = .systemFont(ofSize: 15, weight: .regular)
        titleLabel.textColor = .label
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        valueLabel.textColor = .secondaryLabel
        valueLabel.textAlignment = .right
        slider.addTarget(self, action: #selector(sliderChanged(_:)), for: .valueChanged)

        for view in [titleLabel, valueLabel, slider] {
            view.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(view)
        }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            valueLabel.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            valueLabel.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            valueLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
            slider.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            slider.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            slider.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            slider.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) { fatalError("Created programmatically") }

    func configure(mode: Mode, onBatchChanged: (() -> Void)? = nil) {
        self.mode = mode
        self.onBatchChanged = onBatchChanged
        slider.tintColor = .tintColor
        switch mode {
        case let .parameter(parameter):
            titleLabel.text = parameter.title
            slider.minimumValue = 0
            slider.maximumValue = 100
        case .batchTransparency:
            titleLabel.text = String(localizationKey: "Glass_Region_All_Batch")
            slider.minimumValue = 0
            slider.maximumValue = 100
        case .tabIconSize:
            titleLabel.text = String(localizationKey: "Tab_Bar_Icon_Size")
            slider.minimumValue = 16
            slider.maximumValue = 32
        case .tabTitleSize:
            titleLabel.text = String(localizationKey: "Tab_Bar_Title_Size")
            slider.minimumValue = 8
            slider.maximumValue = 14
        case .edgeFadeTransparency:
            titleLabel.text = String(localizationKey: "Edge_Fade_Transparency")
            slider.minimumValue = 0
            slider.maximumValue = 100
        }
        syncValueFromStore()
    }

    func syncValueFromStore() {
        guard let mode = mode else { return }
        switch mode {
        case let .parameter(parameter):
            let display = SileoGlassTuning.displayValue(for: parameter)
            valueLabel.text = SileoGlassTuning.formatted(display)
            slider.value = Float(round(display * 100))
        case .batchTransparency:
            let display = SileoGlassTuning.batchTransparencyDisplayValue()
            valueLabel.text = SileoGlassTuning.formatted(display)
            slider.value = Float(round(display * 100))
        case .tabIconSize:
            let size = SileoGlassTuning.tabIconSize
            valueLabel.text = String(format: "%.0f pt", size)
            slider.value = Float(size)
        case .tabTitleSize:
            let size = SileoGlassTuning.tabTitleSize
            valueLabel.text = String(format: "%.1f pt", size)
            slider.value = Float(size)
        case .edgeFadeTransparency:
            let display = SileoGlassTuning.edgeFadeTransparency
            valueLabel.text = SileoGlassTuning.formatted(display)
            slider.value = Float(round(display * 100))
        }
    }

    @objc private func sliderChanged(_ sender: UISlider) {
        guard let mode = mode else { return }
        switch mode {
        case let .parameter(parameter):
            let percent = round(sender.value)
            sender.value = percent
            let fraction = CGFloat(percent / 100)
            valueLabel.text = SileoGlassTuning.formatted(fraction)
            SileoGlassTuning.saveDisplayValue(fraction, for: parameter)
            onBatchChanged?()
        case .batchTransparency:
            let percent = round(sender.value)
            sender.value = percent
            let fraction = CGFloat(percent / 100)
            valueLabel.text = SileoGlassTuning.formatted(fraction)
            SileoGlassTuning.saveBatchTransparencyDisplayValue(fraction)
            onBatchChanged?()
        case .tabIconSize:
            let size = round(sender.value)
            sender.value = size
            valueLabel.text = String(format: "%.0f pt", size)
            SileoGlassTuning.saveTabIconSize(CGFloat(size))
        case .tabTitleSize:
            let size = round(sender.value * 2) / 2
            sender.value = size
            valueLabel.text = String(format: "%.1f pt", size)
            SileoGlassTuning.saveTabTitleSize(CGFloat(size))
        case .edgeFadeTransparency:
            let percent = round(sender.value)
            sender.value = percent
            let fraction = CGFloat(percent / 100)
            valueLabel.text = SileoGlassTuning.formatted(fraction)
            SileoGlassTuning.saveEdgeFadeTransparency(fraction)
        }
    }
}

final class SileoGlassTuningViewController: UITableViewController, UIColorPickerViewControllerDelegate {
    private var activeColorMode: SileoGlassForegroundMode?
    private enum Link: Int, CaseIterable {
        case author, feedback, telegram, coffee

        var title: String {
            switch self {
            case .author: return String(localizationKey: "Author")
            case .feedback: return String(localizationKey: "Feedback")
            case .telegram: return String(localizationKey: "Telegram Channel")
            case .coffee: return String(localizationKey: "Buy Me a Coffee")
            }
        }

        var detail: String? {
            switch self {
            case .author: return "Junhong"
            case .feedback: return url.host.map { $0 + url.path }
            case .telegram: return "@junhongdev"
            case .coffee: return nil
            }
        }

        var url: URL {
            let value: String
            switch self {
            case .author: value = "https://mjh.im/"
            case .feedback: value = "https://pingme.pm/sileo"
            case .telegram: value = "https://t.me/junhongdev"
            case .coffee:
                value = "alipays://platformapi/startapp?saId=10000007&qrcode=https%3A%2F%2Fqr.alipay.com%2Ffkx180736inoxop5mkbqh83%3F_s%3Dweb-other&launchKey=c7f8d186-3e05-4668-a7eb-8cf336c2108f-1780370320745"
            }
            return URL(string: value)!
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localizationKey: SileoGlass.usesNativeGlass ? "Native_Liquid_Glass_Settings" : "Simulated Glass Settings")
        tableView.backgroundColor = .sileoBackgroundColor
        if navigationController?.viewControllers.first === self {
            let size = SileoGlass.navigationCapsuleHeight
            let closeButton = SileoGlassButton(frame: CGRect(x: 0, y: 0, width: size, height: size))
            closeButton.usesGlassForeground = true
            closeButton.usesNavigationBarSizing = true
            closeButton.glassInsets = .init(top: 8, leading: 8, bottom: 8, trailing: 8)
            closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
            closeButton.setPreferredSymbolConfiguration(.init(pointSize: 17, weight: .semibold), forImageIn: .normal)
            closeButton.accessibilityLabel = String(localizationKey: "Close")
            closeButton.widthAnchor.constraint(equalToConstant: size).isActive = true
            closeButton.addTarget(self, action: #selector(closeSettings), for: .touchUpInside)
            navigationItem.rightBarButtonItem = SileoGlass.navigationItem(customView: closeButton)
        }
    }

    @objc private func closeSettings() {
        dismiss(animated: true)
    }

    private enum Section { case appearance, opacity, support }
    private var sections: [Section] {
        SileoGlass.usesNativeGlass ? [.appearance, .support] : [.appearance, .opacity, .support]
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch sections[section] {
        case .appearance: return SileoGlass.usesNativeGlass ? 9 : 10
        case .opacity: return SileoGlassRegion.allCases.count + 1
        case .support: return Link.allCases.count
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch sections[section] {
        case .appearance: return String(localizationKey: "Appearance")
        case .opacity: return String(localizationKey: "Glass_Region_Opacity")
        case .support: return String(localizationKey: "About & Support")
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        sections[section] == .opacity ? String(localizationKey: "Glass_Opacity_Explanation") : nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if sections[indexPath.section] == .support {
            let link = Link.allCases[indexPath.row]
            let cell = tableView.dequeueReusableCell(withIdentifier: "SileoGlassAbout") ??
                UITableViewCell(style: .value1, reuseIdentifier: "SileoGlassAbout")
            cell.textLabel?.text = link.title
            cell.detailTextLabel?.text = link.detail
            cell.accessoryType = .disclosureIndicator
            return cell
        }

        if let sliderMode = sliderMode(at: indexPath) {
            let cell = (tableView.dequeueReusableCell(withIdentifier: "SileoGlassSlider") as? SileoGlassSliderCell) ??
                SileoGlassSliderCell(style: .default, reuseIdentifier: "SileoGlassSlider")
            cell.configure(mode: sliderMode) { [weak self, weak cell] in
                guard let cell = cell else { return }
                self?.syncVisibleOpacitySliders(excluding: cell)
            }
            return cell
        }

        if let colorMode = foregroundColorMode(at: indexPath) {
            let cell = tableView.dequeueReusableCell(withIdentifier: "SileoGlassColor") ??
                UITableViewCell(style: .value1, reuseIdentifier: "SileoGlassColor")
            cell.textLabel?.text = colorMode.title
            let custom = SileoGlassTuning.customForegroundColor(for: colorMode)
            let previewColor = custom ?? UIColor.secondaryLabel.resolvedColor(with: colorMode.defaultTraitCollection)
            cell.detailTextLabel?.text = custom.map { SileoGlassTuning.hexString(for: $0, mode: colorMode) }
                ?? String(localizationKey: "Glass_Color_Default")
            let swatch = UIView(frame: CGRect(x: 0, y: 0, width: 20, height: 20))
            swatch.backgroundColor = previewColor
            swatch.layer.cornerRadius = 10
            swatch.layer.borderWidth = 1
            swatch.layer.borderColor = UIColor.separator.cgColor
            cell.accessoryView = swatch
            cell.selectionStyle = .default
            return cell
        }

        if indexPath.row == 0 {
            let cell = tableView.dequeueReusableCell(withIdentifier: "SileoGlassSearchLayout") ??
                UITableViewCell(style: .default, reuseIdentifier: "SileoGlassSearchLayout")
            let title = String(localizationKey: "Separate_Tab_Bar_Search")
            cell.textLabel?.text = title
            cell.selectionStyle = .none
            let control = UISwitch()
            control.accessibilityLabel = title
            control.onTintColor = .tintColor
            control.isOn = TabBar.showsSeparateSearch
            control.addTarget(self, action: #selector(searchLayoutChanged(_:)), for: .valueChanged)
            cell.accessoryView = control
            return cell
        }

        if indexPath.row == 1 {
            let cell = tableView.dequeueReusableCell(withIdentifier: "SileoGlassHideTabTitles") ??
                UITableViewCell(style: .default, reuseIdentifier: "SileoGlassHideTabTitles")
            let title = String(localizationKey: "Hide_Tab_Bar_Titles")
            cell.textLabel?.text = title
            cell.selectionStyle = .none
            let control = UISwitch()
            control.accessibilityLabel = title
            control.onTintColor = .tintColor
            control.isOn = TabBar.hidesTabTitles
            control.addTarget(self, action: #selector(hideTabTitlesChanged(_:)), for: .valueChanged)
            cell.accessoryView = control
            return cell
        }

        if indexPath.row == 2 {
            let cell = tableView.dequeueReusableCell(withIdentifier: "SileoGlassHideFeaturedTab") ??
                UITableViewCell(style: .default, reuseIdentifier: "SileoGlassHideFeaturedTab")
            let title = String(localizationKey: "Hide_Featured_Tab")
            cell.textLabel?.text = title
            cell.selectionStyle = .none
            let control = UISwitch()
            control.accessibilityLabel = title
            control.onTintColor = .tintColor
            control.isOn = TabBar.hidesFeaturedTab
            control.addTarget(self, action: #selector(hideFeaturedTabChanged(_:)), for: .valueChanged)
            cell.accessoryView = control
            return cell
        }

        let cell = tableView.dequeueReusableCell(withIdentifier: "SileoGlassReset") ??
            UITableViewCell(style: .default, reuseIdentifier: "SileoGlassReset")
        cell.textLabel?.text = String(localizationKey: "Restore Defaults")
        cell.textLabel?.textColor = .tintColor
        return cell
    }

    override func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        (cell as? SileoGlassSliderCell)?.syncValueFromStore()
    }

    private func syncVisibleOpacitySliders(excluding activeCell: SileoGlassSliderCell) {
        for cell in tableView.visibleCells {
            guard let sliderCell = cell as? SileoGlassSliderCell, sliderCell !== activeCell else { continue }
            sliderCell.syncValueFromStore()
        }
    }

    private func foregroundColorMode(at indexPath: IndexPath) -> SileoGlassForegroundMode? {
        guard sections[indexPath.section] == .appearance else { return nil }
        if indexPath.row == 6 { return .light }
        if indexPath.row == 7 { return .dark }
        return nil
    }

    private func sliderMode(at indexPath: IndexPath) -> SileoGlassSliderCell.Mode? {
        switch sections[indexPath.section] {
        case .appearance:
            if indexPath.row == 3 { return .tabIconSize }
            if indexPath.row == 4 { return .tabTitleSize }
            if indexPath.row == 5 { return .edgeFadeTransparency }
            return (!SileoGlass.usesNativeGlass && indexPath.row == 8) ? .parameter(.blurStrength) : nil
        case .opacity:
            if indexPath.row == 0 { return .batchTransparency }
            return .parameter(.opacity(SileoGlassRegion.allCases[indexPath.row - 1]))
        case .support:
            return nil
        }
    }

    @objc private func searchLayoutChanged(_ sender: UISwitch) {
        let key = TabBar.separateSearchPreferenceKey
        UserDefaults.standard.set(sender.isOn, forKey: key)
        NotificationCenter.default.post(name: Notification.Name(key), object: nil)
    }

    @objc private func hideTabTitlesChanged(_ sender: UISwitch) {
        let key = TabBar.hideTitlesPreferenceKey
        UserDefaults.standard.set(sender.isOn, forKey: key)
        NotificationCenter.default.post(name: Notification.Name(key), object: nil)
    }

    @objc private func hideFeaturedTabChanged(_ sender: UISwitch) {
        let key = TabBar.hideFeaturedTabPreferenceKey
        UserDefaults.standard.set(sender.isOn, forKey: key)
        NotificationCenter.default.post(name: Notification.Name(key), object: nil)
    }

    private func presentColorOptions(for mode: SileoGlassForegroundMode, sourceRect: CGRect) {
        let sheet = UIAlertController(title: mode.title, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: String(localizationKey: "Glass_Color_Reset_Default"), style: .default) { [weak self] _ in
            SileoGlassTuning.saveForegroundColor(nil, for: mode)
            self?.tableView.reloadData()
        })
        sheet.addAction(UIAlertAction(title: String(localizationKey: "Glass_Color_Pick_Custom"), style: .default) { [weak self] _ in
            guard let self = self else { return }
            self.activeColorMode = mode
            let picker = UIColorPickerViewController()
            picker.delegate = self
            picker.supportsAlpha = true
            picker.selectedColor = SileoGlassTuning.customForegroundColor(for: mode)
                ?? UIColor.secondaryLabel.resolvedColor(with: mode.defaultTraitCollection)
            self.present(picker, animated: true)
        })
        sheet.addAction(UIAlertAction(title: String(localizationKey: "Cancel"), style: .cancel))
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = tableView
            popover.sourceRect = sourceRect
        }
        present(sheet, animated: true)
    }

    func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) {
        guard let mode = activeColorMode else { return }
        SileoGlassTuning.saveForegroundColor(viewController.selectedColor, for: mode)
        tableView.reloadData()
    }

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        guard let mode = activeColorMode else { return }
        SileoGlassTuning.saveForegroundColor(viewController.selectedColor, for: mode)
        activeColorMode = nil
        tableView.reloadData()
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let resetRow = SileoGlass.usesNativeGlass ? 8 : 9
        if let colorMode = foregroundColorMode(at: indexPath) {
            presentColorOptions(for: colorMode, sourceRect: tableView.rectForRow(at: indexPath))
        } else if sections[indexPath.section] == .appearance, indexPath.row == resetRow {
            SileoGlassTuning.reset()
            tableView.reloadData()
        } else if sections[indexPath.section] == .support {
            let link = Link.allCases[indexPath.row]
            if link == .coffee {
                UIApplication.shared.open(link.url, options: [:]) { [weak self] opened in
                    guard !opened, let self = self else { return }
                    let alert = UIAlertController(title: String(localizationKey: "Buy Me a Coffee"),
                                                  message: String(localizationKey: "Could not open Alipay."),
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: String(localizationKey: "OK"), style: .default))
                    self.present(alert, animated: true)
                }
            } else {
                UIApplication.shared.open(link.url)
            }
        }
        tableView.deselectRow(at: indexPath, animated: true)
    }
}

final class SileoGlassView: UIView {
    var cornerRadius: CGFloat? { didSet { if cornerRadius != oldValue { setNeedsLayout() } } }
    var region: SileoGlassRegion = .content {
        didSet { if region != oldValue { refreshGlassParameters() } }
    }
    var accentColor: UIColor? { didSet { if accentColor != oldValue { refreshAppearance() } } }
    var isPressed = false {
        didSet {
            guard isPressed != oldValue else { return }
            updatePressedState()
        }
    }

    private static let rimImage = UIImage(named: "LiquidGlassRim")?
        .resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: 32, bottom: 0, right: 32), resizingMode: .stretch)
    private static let shadowImage = UIImage(named: "LiquidGlassShadow")?
        .resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: 54, bottom: 0, right: 54), resizingMode: .stretch)

    private let blur = UIVisualEffectView()
    private let fill = UIView()
    private lazy var shadow = UIImageView(image: Self.shadowImage)
    private lazy var rim = UIImageView(image: Self.rimImage)
    private var lastArtworkSize: CGSize?
    private var blurAnimator: UIViewPropertyAnimator?
    private var blurNeedsRebuild = true
    private var blurSyncScheduled = false

    convenience init(region: SileoGlassRegion) {
        self.init(frame: .zero)
        self.region = region
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        tag = SILEO_GLASS_TAG
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        blur.clipsToBounds = true
        if !SileoGlass.usesNativeGlass {
            if #available(iOS 13.0, *) {
                layer.cornerCurve = .continuous
                blur.layer.cornerCurve = .continuous
                fill.layer.cornerCurve = .continuous
            }
            addSubview(shadow)
            addSubview(blur)
            addSubview(fill)
            addSubview(rim)
        } else {
            addSubview(blur)
            addSubview(fill)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(refreshAppearance),
                                               name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(rebuildBlur),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(rebuildBlur),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshGlassParameters),
                                               name: SileoGlassTuning.parametersDidChange, object: nil)
        refreshAppearance()
    }

    required init?(coder: NSCoder) { fatalError("Created programmatically") }

    override var bounds: CGRect {
        get { super.bounds }
        set {
            var normalized = newValue
            normalized.origin = .zero
            super.bounds = normalized
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        stopBlurAnimator()
    }

    private func updatePressedState() {
        let dark = traitCollection.userInterfaceStyle == .dark
        if SileoGlass.usesNativeGlass {
            blur.contentView.backgroundColor = isPressed
                ? UIColor(white: dark ? 1 : 0, alpha: dark ? 0.14 : 0.08) : .clear
        } else {
            refreshFillColor()
        }
    }

    private func refreshFillColor() {
        let solid = UIAccessibility.isReduceTransparencyEnabled
        let dark = traitCollection.userInterfaceStyle == .dark
        let opacity = solid ? 1 : SileoGlassTuning.value(for: .opacity(region))
        let neutral = dark ? UIColor(red: 0.13, green: 0.13, blue: 0.15, alpha: 1) : .white
        let baseAlpha: CGFloat
        if solid {
            baseAlpha = 1
        } else if accentColor != nil {
            baseAlpha = 0.72 + 0.28 * opacity
        } else {
            baseAlpha = max(0.05, opacity)
        }
        if isPressed {
            if accentColor != nil {
                fill.backgroundColor = (accentColor ?? neutral).withAlphaComponent(max(0.55, baseAlpha * 0.82))
            } else {
                let pressedAlpha = min(1, baseAlpha + (dark ? 0.12 : 0.08))
                let pressedTone = dark
                    ? UIColor(white: 1, alpha: pressedAlpha)
                    : UIColor(white: baseAlpha < 0.15 ? 0 : 0.92, alpha: pressedAlpha)
                fill.backgroundColor = pressedTone
            }
        } else {
            fill.backgroundColor = (accentColor ?? neutral).withAlphaComponent(baseAlpha)
        }
    }

    @objc func refreshAppearance() {
        let solid = UIAccessibility.isReduceTransparencyEnabled
        let native = SileoGlass.usesNativeGlass
        let dark = traitCollection.userInterfaceStyle == .dark

        if native {
            let neutral = dark ? UIColor(white: 0.12, alpha: 1) : .white
            fill.backgroundColor = (accentColor ?? neutral).withAlphaComponent(solid ? 1 : accentColor == nil ? 0.36 : 0.6)
            fill.isHidden = !solid && blur.effect != nil
            blur.isHidden = solid
            updatePressedState()
            rebuildBlur()
        } else {
            let opacity = solid ? 1 : SileoGlassTuning.value(for: .opacity(region))
            refreshFillColor()
            shadow.alpha = dark ? (0.34 + 0.30 * opacity) : (0.20 + 0.18 * opacity)
            rim.alpha = 0.42 + 0.25 * opacity
            blur.isHidden = solid || SileoGlassTuning.blurFraction <= 0.001
            scheduleBlurSync()
        }
        setNeedsLayout()
    }

    @objc private func refreshGlassParameters() {
        if !SileoGlass.usesNativeGlass { refreshAppearance() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopBlurAnimator()
        } else {
            rebuildBlur()
        }
    }

    private func stopBlurAnimator() {
        if blurAnimator?.state == .active {
            blurAnimator?.stopAnimation(true)
        } else if blurAnimator?.state == .stopped {
            blurAnimator?.finishAnimation(at: .current)
        }
        blurAnimator = nil
    }

    @objc private func rebuildBlur() {
        blurNeedsRebuild = true
        if window != nil, SileoGlass.usesNativeGlass {
            updateBlur()
        } else {
            scheduleBlurSync()
        }
    }

    private func scheduleBlurSync() {
        guard window != nil, !blurSyncScheduled else { return }
        blurSyncScheduled = true
        // Starting a paused effect inside a navigation transition can freeze the docking bar.
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.blurSyncScheduled = false
            guard self.window != nil else { return }
            var responder: UIResponder? = self
            while let current = responder {
                if let controller = current as? UIViewController, let coordinator = controller.transitionCoordinator,
                   coordinator.animate(alongsideTransition: nil, completion: { [weak self] _ in self?.scheduleBlurSync() }) {
                    return
                }
                responder = current.next
            }
            self.updateBlur()
        }
    }

    private func updateBlur() {
        let solid = UIAccessibility.isReduceTransparencyEnabled
        if #available(iOS 26.0, *), SileoGlass.usesNativeGlass {
            if solid {
                blur.effect = nil
            } else if blurNeedsRebuild {
                let effect = UIGlassEffect(style: .regular)
                effect.isInteractive = true
                if let accentColor = accentColor {
                    effect.tintColor = accentColor
                } else if region == .downloadQueue || region == .content {
                    effect.tintColor = UIColor { traits in
                        traits.userInterfaceStyle == .dark
                            ? UIColor(white: 1, alpha: 0.10)
                            : UIColor(white: 0, alpha: 0.05)
                    }
                } else {
                    effect.tintColor = nil
                }
                blur.effect = effect
            }
            fill.isHidden = !solid
        } else {
            let fraction = solid ? 0 : SileoGlassTuning.blurFraction
            blur.isHidden = fraction <= 0.001
            if blur.isHidden {
                stopBlurAnimator()
                blur.effect = nil
            } else {
                if blurNeedsRebuild || blurAnimator == nil || blurAnimator?.state == .stopped {
                    stopBlurAnimator()
                    blur.effect = nil
                    let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak blur = blur] in
                        blur?.effect = UIBlurEffect(style: .systemUltraThinMaterial)
                    }
                    animator.pausesOnCompletion = true
                    blurAnimator = animator
                }
                if let animator = blurAnimator,
                   animator.state == .inactive || abs(animator.fractionComplete - fraction) > 0.001 {
                    animator.fractionComplete = fraction
                }
            }
        }
        blurNeedsRebuild = false
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        refreshAppearance()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        let native = SileoGlass.usesNativeGlass
        let maxRadius = min(bounds.width, bounds.height) / 2
        let radius = native ? max(0, min(cornerRadius ?? maxRadius, maxRadius)) : cornerRadius == 0 ? 0 : maxRadius
        blur.frame = bounds
        fill.frame = bounds

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.cornerRadius = radius
        blur.layer.cornerRadius = radius
        fill.layer.cornerRadius = radius

        if !native {
            let solid = UIAccessibility.isReduceTransparencyEnabled
            let dark = traitCollection.userInterfaceStyle == .dark
            blur.layer.borderWidth = solid || radius == 0 ? 0 : 1 / max(1, traitCollection.displayScale)
            blur.layer.borderColor = UIColor(white: 1, alpha: dark ? 0.22 : 0.62).cgColor
            shadow.isHidden = radius == 0
            rim.isHidden = radius == 0
            let scale = min(1, bounds.height / 60)
            if radius == 0 {
                lastArtworkSize = nil
            } else if lastArtworkSize != bounds.size {
                lastArtworkSize = bounds.size
                layoutArtwork(shadow, inset: 24 * scale, sourceHeight: 108)
                layoutArtwork(rim, inset: 2 * scale, sourceHeight: 64)
            }
        }
        CATransaction.commit()

        if #available(iOS 26.0, *), native {
            blur.cornerConfiguration = .capsule(maximumRadius: radius)
            if region == .downloadQueue || region == .content {
                let dark = traitCollection.userInterfaceStyle == .dark
                layer.shadowColor = UIColor.black.cgColor
                layer.shadowOpacity = dark ? 0.25 : 0.10
                layer.shadowRadius = 8
                layer.shadowOffset = CGSize(width: 0, height: 2)
                layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
            }
            SileoApplyGlassOptics(blur.layer)
        }
        if blurNeedsRebuild { scheduleBlurSync() }
    }

    private func layoutArtwork(_ view: UIImageView, inset: CGFloat, sourceHeight: CGFloat) {
        let scale = (bounds.height + 2 * inset) / sourceHeight
        view.transform = .identity
        view.bounds = CGRect(x: 0, y: 0, width: (bounds.width + 2 * inset) / scale, height: sourceHeight)
        view.center = CGPoint(x: bounds.midX, y: bounds.midY)
        view.transform = CGAffineTransform(scaleX: scale, y: scale)
    }
}

class SileoGlassButton: UIButton {
    var glassProminent = false { didSet { if glassProminent != oldValue { refreshGlass() } } }
    var glassRegion: SileoGlassRegion? { didSet { if glassRegion != oldValue { refreshGlass() } } }
    private var surfaceRegion: SileoGlassRegion {
        glassRegion ?? (usesNavigationBarSizing ? .navigation : .content)
    }
    var glassEnabled = true { didSet { if glassEnabled != oldValue { refreshGlass() } } }
    var usesGlassForeground = false { didSet { if usesGlassForeground != oldValue { refreshGlass() } } }
    var glassForegroundColor: UIColor? { didSet { refreshGlass() } }
    var glassFont = UIFont.systemFont(ofSize: 16, weight: .semibold) { didSet { refreshGlass() } }
    var wrapsGlassTitle = false { didSet { refreshGlass() } }
    var glassInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12) { didSet { refreshGlass() } }
    var usesNavigationBarSizing = false {
        didSet {
            guard usesNavigationBarSizing != oldValue else { return }
            if usesNavigationBarSizing { translatesAutoresizingMaskIntoConstraints = false }
            navigationHeightConstraint.isActive = usesNavigationBarSizing
            refreshGlass()
            invalidateIntrinsicContentSize()
        }
    }
    private lazy var navigationHeightConstraint = heightAnchor.constraint(equalToConstant: SileoGlass.navigationCapsuleHeight)
    private var glassReady = false
    private var isRefreshingGlass = false
    private var normalTitle: String?
    private var normalImage: UIImage?

    override init(frame: CGRect) {
        super.init(frame: frame)
        prepareGlass()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        glassFont = titleLabel?.font ?? glassFont
        prepareGlass()
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        glassFont = titleLabel?.font ?? glassFont
        refreshGlass()
    }

    private func prepareGlass() {
        glassReady = true
        adjustsImageWhenHighlighted = false
        if !SileoGlass.usesNativeGlass {
            clipsToBounds = false
        }
        NotificationCenter.default.addObserver(self, selector: #selector(glassParametersDidChange),
                                               name: SileoGlassTuning.parametersDidChange, object: nil)
        refreshGlass()
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: SileoGlassTuning.parametersDidChange, object: nil)
    }

    @objc private func glassParametersDidChange() {
        if usesGlassForeground { refreshGlass() }
    }

    private var resolvedGlassForegroundColor: UIColor? {
        usesGlassForeground ? SileoGlassTuning.foregroundColor : glassForegroundColor
    }

    func refreshGlass() {
        guard glassReady, !isRefreshingGlass else { return }
        isRefreshingGlass = true
        defer { isRefreshingGlass = false }
        guard glassEnabled else {
            configuration = nil
            subviews.filter { $0 is SileoGlassView }.forEach { $0.removeFromSuperview() }
            updatePlainAppearance()
            setNeedsLayout()
            return
        }
        backgroundColor = .clear
        let foreground = resolvedGlassForegroundColor ?? (glassProminent ? .white : tintColor ?? .label)
        if #available(iOS 26.0, *), SileoGlass.usesNativeGlass, !usesNavigationBarSizing {
            subviews.filter { $0 is SileoGlassView }.forEach { $0.removeFromSuperview() }
            var style: UIButton.Configuration = glassProminent ? .prominentGlass() : .glass()
            style.cornerStyle = .capsule
            style.buttonSize = .medium
            let currentTitle = normalTitle ?? title(for: .normal) ?? configuration?.title
            let currentImage = normalImage ?? image(for: .normal) ?? configuration?.image
            style.contentInsets = (currentTitle == nil && currentImage != nil) ? .zero : glassInsets
            style.title = currentTitle
            if wrapsGlassTitle {
                style.titleLineBreakMode = .byWordWrapping
                style.titleAlignment = .center
            }
            let resolvedForeground = foreground.resolvedColor(with: traitCollection)
            style.image = currentImage?.withTintColor(resolvedForeground, renderingMode: .alwaysOriginal)
            if glassProminent {
                style.baseBackgroundColor = tintColor
            }
            style.baseForegroundColor = resolvedForeground
            style.imageColorTransformer = UIConfigurationColorTransformer { _ in resolvedForeground }
            let font = glassFont
            style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var result = attributes
                result.font = font
                result.foregroundColor = resolvedForeground
                return result
            }
            configuration = style
        } else {
            if configuration != nil { configuration = nil }
            let glass = SileoGlass.surface(in: self, insets: surfaceInsets,
                                           region: surfaceRegion)
            glass.accentColor = glassProminent ? tintColor : nil
            glass.isPressed = isHighlighted
            titleLabel?.font = glassFont
            if wrapsGlassTitle {
                titleLabel?.numberOfLines = 2
                titleLabel?.lineBreakMode = .byWordWrapping
                titleLabel?.textAlignment = .center
            }
            contentEdgeInsets = UIEdgeInsets(top: glassInsets.top, left: glassInsets.leading,
                                            bottom: glassInsets.bottom, right: glassInsets.trailing)
            setTitleColor(foreground, for: .normal)
            setTitleColor(foreground.withAlphaComponent(0.45), for: .disabled)
            if !glassProminent, resolvedGlassForegroundColor != nil,
               tintColor?.resolvedColor(with: traitCollection) != foreground.resolvedColor(with: traitCollection) {
                tintColor = foreground
            }
        }
        setNeedsLayout()
    }

    func updatePlainAppearance() {
        backgroundColor = .clear
        setTitleColor(tintColor, for: .normal)
        setTitleColor(tintColor.withAlphaComponent(0.45), for: .disabled)
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        guard usesNavigationBarSizing else { return size }
        let height = SileoGlass.navigationCapsuleHeight
        return CGSize(width: max(size.width, height), height: height)
    }

    override func setTitle(_ title: String?, for state: UIControl.State) {
        if state == .normal { normalTitle = title }
        super.setTitle(title, for: state)
        refreshGlass()
    }

    override func setImage(_ image: UIImage?, for state: UIControl.State) {
        if state == .normal { normalImage = image }
        super.setImage(image, for: state)
        refreshGlass()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        refreshGlass()
    }

    override var isHighlighted: Bool {
        didSet {
            guard glassReady, isHighlighted != oldValue else { return }
            guard glassEnabled else {
                updatePlainAppearance()
                return
            }
            guard !SileoGlass.usesNativeGlass || usesNavigationBarSizing else { return }
            (subviews.first { $0 is SileoGlassView } as? SileoGlassView)?.isPressed = isHighlighted
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard glassEnabled else { return }
        if SileoGlass.usesNativeGlass && !usesNavigationBarSizing {
            SileoApplyGlassOptics(layer)
        } else {
            SileoGlass.surface(in: self, insets: surfaceInsets,
                               region: surfaceRegion).isPressed = isHighlighted
        }
    }

    private var surfaceInsets: UIEdgeInsets {
        guard usesNavigationBarSizing, title(for: .normal)?.isEmpty != false else { return .zero }
        let dx = max(0, (bounds.width - bounds.height) / 2)
        let dy = max(0, (bounds.height - bounds.width) / 2)
        return UIEdgeInsets(top: dy, left: dx, bottom: dy, right: dx)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        refreshGlass()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let dx = max(0, (44 - bounds.width) / 2)
        let dy = max(0, (44 - bounds.height) / 2)
        return bounds.insetBy(dx: -dx, dy: -dy).contains(point)
    }
}

final class SileoGlassToolbar: UIToolbar {
    var glassRegion: SileoGlassRegion = .content {
        didSet { if glassRegion != oldValue { setNeedsLayout() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        SileoGlass.style(toolbar: self)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        SileoGlass.style(toolbar: self)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if items?.isEmpty == false {
            SileoGlass.surface(in: self, insets: UIEdgeInsets(top: 2, left: 8, bottom: 2, right: 8), radius: 18,
                               region: glassRegion)
        } else {
            // Section headers own one flat material; their action controls share it.
            SileoGlass.surface(in: self, radius: 0, region: glassRegion)
        }
    }
}

class SileoGlassTextField: UITextField {
    var glassRegion: SileoGlassRegion = .content {
        didSet { if glassRegion != oldValue { setNeedsLayout() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        prepareGlass()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        prepareGlass()
    }

    private func prepareGlass() {
        borderStyle = .none
        backgroundColor = .clear
        if !SileoGlass.usesNativeGlass { clipsToBounds = false }
        SileoGlass.surface(in: self, radius: 18, region: glassRegion)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        SileoGlass.surface(in: self, radius: 18, region: glassRegion)
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: max(144, size.width), height: max(44, size.height))
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        super.textRect(forBounds: bounds.insetBy(dx: 14, dy: 0))
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        super.editingRect(forBounds: bounds.insetBy(dx: 14, dy: 0))
    }

    override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
        super.placeholderRect(forBounds: bounds.insetBy(dx: 14, dy: 0))
    }
}
