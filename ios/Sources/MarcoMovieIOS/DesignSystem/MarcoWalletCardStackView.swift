// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Tactile Physical Card Deck, Poster Cards, Shared-Element Detail Dock & Floating 3-Way Pill Bar

import MarcoIOSCore
import UIKit

// MARK: - Unified Wallet Hub Tabs (Bottom 3-Way Floating Pills)

public enum MarcoWalletHubTab: Int, CaseIterable, Sendable {
    case subscriptions = 0
    case live = 1
    case netdisk = 2

    public var title: String {
        switch self {
        case .subscriptions: return "订阅源"
        case .live: return "直播源"
        case .netdisk: return "网盘"
        }
    }

    public var headerTitle: String { title }

    public var symbolName: String {
        switch self {
        case .subscriptions: return "rectangle.stack.fill"
        case .live: return "tv.fill"
        case .netdisk: return "icloud.fill"
        }
    }

    public var accessibilityIdentifier: String {
        switch self {
        case .subscriptions: return "marco.wallet.tab.subscriptions"
        case .live: return "marco.wallet.tab.live"
        case .netdisk: return "marco.wallet.tab.netdisk"
        }
    }
}

// MARK: - Poster Motif Style

/// Shared poster artwork for the deck and its enlarged detail card.
public enum MarcoWalletPosterPattern: Int, CaseIterable, Sendable {
    case editorialMonogram = 0
    case diagonalRibbon = 1
    case studioCircles = 2
    case swissGrid = 3
    case orbit
    case waves
    case gingham
    case arches
    case pebbles
    case burst
    case folds
}

// MARK: - Detail Quick-Action Tile Spec (Rounded Icon+Label Row under Docked Card)

public struct MarcoWalletQuickActionSpec {
    public let title: String
    public let symbolName: String
    public let tint: UIColor?
    public let isDestructive: Bool
    public let accessibilityIdentifier: String?
    public let handler: () -> Void

    public init(
        title: String,
        symbolName: String,
        tint: UIColor? = nil,
        isDestructive: Bool = false,
        accessibilityIdentifier: String? = nil,
        handler: @escaping () -> Void
    ) {
        self.title = title
        self.symbolName = symbolName
        self.tint = tint
        self.isDestructive = isDestructive
        self.accessibilityIdentifier = accessibilityIdentifier
        self.handler = handler
    }
}

// MARK: - Wallet Card Descriptor

/// Visual & interactive specification for a single physical poster card inside `MarcoWalletCardStackView`.
/// In centered layouts the first tap focuses a background card. Tapping the face opens its detail.
public struct MarcoWalletCardSpec {
    public let id: String
    public let title: String
    public let tag: String
    public let subtitle: String
    public let statusText: String
    public let brandIcon: MarcoResourceBrandIcon?
    public let monogramText: String?
    public let posterPattern: MarcoWalletPosterPattern
    public let detailTitle: String?
    public let detailSubtitle: String?
    public let quickActions: [MarcoWalletQuickActionSpec]
    public let accessibilityIdentifier: String?
    /// Lazy builder returning the full interactive content view displayed below the docked card.
    public let expandedBodyBuilder: (() -> UIView)?
    /// Callback fired after a docked card finishes returning to the physical deck.
    public let onPutBack: (() -> Void)?
    /// Tap handler (invoked directly when `expandedBodyBuilder == nil`, or notified when expanding).
    public let onTap: () -> Void

    public init(
        id: String,
        title: String,
        tag: String = "",
        subtitle: String = "",
        statusText: String = "",
        brandIcon: MarcoResourceBrandIcon? = nil,
        monogramText: String? = nil,
        posterPattern: MarcoWalletPosterPattern = .editorialMonogram,
        detailTitle: String? = nil,
        detailSubtitle: String? = nil,
        quickActions: [MarcoWalletQuickActionSpec] = [],
        accessibilityIdentifier: String? = nil,
        expandedBodyBuilder: (() -> UIView)? = nil,
        onPutBack: (() -> Void)? = nil,
        onTap: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.tag = tag
        self.subtitle = subtitle
        self.statusText = statusText
        self.brandIcon = brandIcon
        self.monogramText = monogramText
        self.posterPattern = posterPattern
        self.detailTitle = detailTitle
        self.detailSubtitle = detailSubtitle
        self.quickActions = quickActions
        self.accessibilityIdentifier = accessibilityIdentifier
        self.expandedBodyBuilder = expandedBodyBuilder
        self.onPutBack = onPutBack
        self.onTap = onTap
    }
}

// MARK: - Quick-Action Rounded Tile Row (Matches Reference Detail Action Strip)

public final class MarcoWalletQuickActionTilesRow: UIView {
    private let stackView = UIStackView()

    public init(actions: [MarcoWalletQuickActionSpec]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setup(actions: actions)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(actions: [MarcoWalletQuickActionSpec]) {
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .horizontal
        stackView.spacing = 10
        stackView.distribution = .fillEqually
        stackView.alignment = .fill
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        for spec in actions {
            let tile = makeTile(for: spec)
            stackView.addArrangedSubview(tile)
        }
    }

    private func makeTile(for spec: MarcoWalletQuickActionSpec) -> UIControl {
        let tile = UIControl()
        tile.translatesAutoresizingMaskIntoConstraints = false
        tile.accessibilityIdentifier = spec.accessibilityIdentifier
        tile.backgroundColor = MarcoColors.cardSurface
        tile.applyContinuousCorners(16)
        tile.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        tile.heightAnchor.constraint(equalToConstant: 66).isActive = true

        let fg: UIColor
        if spec.isDestructive {
            fg = MarcoColors.destructive
        } else if let custom = spec.tint {
            fg = custom
        } else {
            fg = MarcoColors.primaryText
        }

        let inner = UIStackView()
        inner.translatesAutoresizingMaskIntoConstraints = false
        inner.axis = .vertical
        inner.alignment = .center
        inner.spacing = 5
        inner.isUserInteractionEnabled = false
        tile.addSubview(inner)

        let iconView = UIImageView(image: MarcoSymbols.image(
            spec.symbolName,
            pointSize: 18,
            weight: .semibold,
            hierarchicalColor: fg
        ))
        iconView.contentMode = .scaleAspectFit

        let titleLbl = UILabel()
        titleLbl.text = spec.title
        titleLbl.font = UIFont.systemFont(ofSize: 11.5, weight: .semibold)
        titleLbl.textColor = spec.isDestructive ? MarcoColors.destructive : MarcoColors.primaryText
        titleLbl.numberOfLines = 1
        titleLbl.adjustsFontSizeToFitWidth = true
        titleLbl.minimumScaleFactor = 0.80

        inner.addArrangedSubview(iconView)
        inner.addArrangedSubview(titleLbl)

        NSLayoutConstraint.activate([
            inner.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            inner.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            inner.leadingAnchor.constraint(greaterThanOrEqualTo: tile.leadingAnchor, constant: 6),
            inner.trailingAnchor.constraint(lessThanOrEqualTo: tile.trailingAnchor, constant: -6),
        ])

        tile.addAction(UIAction { [weak tile] _ in
            MarcoHaptics.selection()
            if let tile = tile {
                UIView.animate(withDuration: 0.12, animations: {
                    tile.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
                }) { _ in
                    UIView.animate(withDuration: 0.22, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.5) {
                        tile.transform = .identity
                    }
                }
            }
            spec.handler()
        }, for: .touchUpInside)

        return tile
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            for view in stackView.arrangedSubviews {
                view.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            }
        }
    }
}

// MARK: - Individual Physical Poster Pass Card View

@MainActor
private extension MarcoWalletPosterPattern {
    static func color(_ rgb: UInt32) -> UIColor {
        UIColor(red: CGFloat(rgb >> 16) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    var colors: (paper: UInt32, ink: UInt32) {
        switch self {
        case .editorialMonogram: return (0xFF5225, 0x171319)
        case .diagonalRibbon:    return (0xFFFBF0, 0x1836A6)
        case .studioCircles:     return (0xFFBBDA, 0x4C0B2D)
        case .swissGrid:         return (0x18151B, 0xFFF7E9)
        case .orbit:             return (0x2426AE, 0xFFFFFF)
        case .waves:             return (0x004632, 0xFFF4DB)
        case .gingham:           return (0xFFF0D6, 0x8E161C)
        case .arches:            return (0xFFFDF5, 0x19181C)
        case .pebbles:           return (0xD7BCFF, 0x281043)
        case .burst:             return (0xFFDC29, 0x1B154D)
        case .folds:             return (0x5F0830, 0xFFC2DE)
        }
    }

    func draw(in context: CGContext) {
        func fill(_ color: UInt32) {
            context.setFillColor(Self.color(color).cgColor)
        }
        func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UInt32) {
            fill(color)
            context.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UInt32) {
            fill(color)
            context.fillEllipse(in: CGRect(x: x, y: y, width: w, height: h))
        }
        func polygon(_ points: [(CGFloat, CGFloat)], _ color: UInt32) {
            fill(color)
            context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            context.fillPath()
        }

        block(0, 0, 352, 200, colors.paper)
        switch self {
        case .editorialMonogram:
            break // Display type fills the entire centre.
        case .diagonalRibbon:
            for (index, color) in ([0xFF4E68, 0x203AE6, 0x91CEFF, 0xD9F340] as [UInt32]).enumerated() {
                let x = 176 + CGFloat(index) * 48
                polygon([(x, 0), (x + 49, 0), (x + 136, 200), (x + 87, 200)], color)
            }
            polygon([(274, 200), (352, 47), (352, 200)], 0x14238B)
        case .studioCircles:
            context.translateBy(x: 296, y: 114)
            context.setStrokeColor(Self.color(0xFFFCED).cgColor)
            context.setLineWidth(10)
            for _ in 0..<6 {
                context.strokeEllipse(in: CGRect(x: -29, y: -111, width: 58, height: 100))
                context.rotate(by: .pi / 3)
            }
            oval(-29, -29, 58, 58, 0xFF4427)
        case .swissGrid:
            block(176, 0, 88, 100, 0xFF5023)
            block(264, 0, 88, 100, 0xAB91FF)
            block(176, 100, 88, 100, 0x18C898)
            block(264, 100, 88, 100, 0xFFCA26)
            oval(176, 6, 88, 88, 0xFFDE38)
            polygon([(264, 100), (352, 0), (352, 100)], 0x5931BB)
            polygon([(176, 200), (220, 100), (264, 200)], 0x003B34)
        case .orbit:
            for ring in 0..<5 {
                let radius = 126 - CGFloat(ring) * 22
                oval(296 - radius, 114 - radius, radius * 2, radius * 2, ring.isMultiple(of: 2) ? 0x89C9FF : 0x141062)
            }
            oval(197, 32, 35, 35, 0xFF613E)
            oval(270, 175, 20, 20, 0xFFDE56)
        case .waves:
            oval(238, 21, 74, 74, 0xF6D759)
            context.setStrokeColor(Self.color(0x70E1AB).cgColor)
            context.setLineWidth(5)
            for i in 0..<14 {
                let y = 90 + CGFloat(i) * 10
                context.move(to: CGPoint(x: 177, y: y))
                context.addCurve(to: CGPoint(x: 365, y: y - 30),
                                 control1: CGPoint(x: 233, y: y - 99),
                                 control2: CGPoint(x: 285, y: y + 77))
                context.strokePath()
            }
        case .gingham:
            for row in 0..<5 {
                block(0, CGFloat(row) * 42, 352, 21, 0xFFB5A2)
            }
            for index in 0..<9 {
                let offset = CGFloat(index) * 42
                block(offset, 0, 21, 200, 0xFFB5A2)
                for row in 0..<5 {
                    block(offset, CGFloat(row) * 42, 21, 21, 0xDB4539)
                }
            }
            oval(-103, -51, 332, 302, colors.paper)
        case .arches:
            for (i, color) in ([0xC2ED28, 0x77C7FF, 0xFF692B] as [UInt32]).enumerated() {
                let x = 10 + CGFloat(i) * 113
                let y: CGFloat = i == 1 ? 81 : (i == 2 ? 116 : 99)
                oval(x, y, 105, 105, color)
                block(x, y + 52, 105, 70, color)
                for eye in [x + 30, x + 59] {
                    oval(eye, y + 28, 17, 17, 0xFFFFFF)
                    oval(eye + CGFloat(i) * 4, y + 33, 9, 9, 0x16141D)
                }
            }
        case .pebbles:
            let stones: [UInt32] = [0xFF472D, 0x422066, 0x026D58, 0xFF93CC, 0xF3B323, 0x441FFF]
            for col in 0..<5 {
                for row in 0..<5 {
                    let x = 171 + CGFloat(col) * 39
                    let y = CGFloat(row) * 48 - (col.isMultiple(of: 2) ? 16 : 0)
                    oval(x, y, 37, 46, stones[(row * 2 + col * 5) % stones.count])
                }
            }
        case .burst:
            context.translateBy(x: 296, y: 114)
            var vertices: [(CGFloat, CGFloat)] = []
            for i in 0..<32 {
                let angle = CGFloat(i) * .pi / 16
                let radius: CGFloat = i.isMultiple(of: 2) ? 128 : 75
                vertices.append((cos(angle) * radius, sin(angle) * radius))
            }
            polygon(vertices, 0x3825CC)
            oval(-45, -45, 90, 90, 0xFF5F3E)
        case .folds:
            let swatches: [UInt32] = [0xFF67A6, 0xB40054, 0xF01F72, 0xFFC1DB, 0x890942]
            for col in 0..<4 {
                for row in 0..<4 {
                    let x = 176 + CGFloat(col) * 50
                    let y = CGFloat(row) * 50
                    let i = (row * 2 + col) % swatches.count
                    block(x, y, 50, 50, swatches[i])
                    let tip = row.isMultiple(of: 2) ? x : x + 50
                    polygon([(x, y), (x + 50, y), (tip, y + 50)], swatches[(i + 2) % swatches.count])
                }
            }
        }
    }
}

/// The deck, detail header and subsequent account refreshes share one finish per
/// icon or print. All compositing runs at a fixed design size, never in the scroll loop.
@MainActor
private final class WalletCardFinish {
    static let size = CGSize(width: 352, height: 200)
    static let stampEdge: CGFloat = 134
    static let stampCenter = CGPoint(x: 264, y: 99)

    private static let cache = NSCache<NSString, WalletCardFinish>()

    static func finish(brand: MarcoResourceBrandIcon?, pattern: MarcoWalletPosterPattern) -> WalletCardFinish {
        let key = (brand?.rawValue ?? "print-\(pattern.rawValue)") as NSString
        if let existing = cache.object(forKey: key) { return existing }
        let finish = WalletCardFinish(brand: brand, pattern: pattern)
        cache.setObject(finish, forKey: key)
        return finish
    }

    let face: UIImage
    let emblem: UIImage?
    let rim: [CGColor]
    let ink: UIColor

    private init(brand: MarcoResourceBrandIcon?, pattern: MarcoWalletPosterPattern) {
        let base = brand?.colorEnd ?? MarcoWalletPosterPattern.color(pattern.colors.paper)
        let light = brand?.colorStart ?? base
        ink = brand == nil ? MarcoWalletPosterPattern.color(pattern.colors.ink) : .white
        rim = [Self.tint(light, toward: 1, by: 0.76), light,
               Self.tint(base, toward: 0, by: 0.24), Self.tint(base, toward: 0, by: 0.54)].map(\.cgColor)
        let format = UIGraphicsImageRendererFormat()
        format.preferredRange = .standard
        format.scale = 2
        let glyph = brand.map {
            MarcoResourceBrandIcons.glyphImage(for: $0, size: CGSize(width: 116, height: 116))
        }
        emblem = glyph.map { Self.raisedEmblem($0, base: base, light: light, format: format) }

        format.opaque = true
        face = UIGraphicsImageRenderer(size: Self.size, format: format).image { renderer in
            let cg = renderer.cgContext
            cg.saveGState()
            if let glyph = glyph {
                // The same silhouette and pigments as the app's drive icon.
                Self.gradient(cg, [Self.tint(base, toward: 0, by: 0.48),
                                   Self.tint(base, toward: 0, by: 0.30), base, light],
                              from: CGPoint(x: 0, y: 156), to: CGPoint(x: 347, y: 36))
                glyph.draw(in: CGRect(x: 107, y: -58, width: 314, height: 314),
                           blendMode: .normal, alpha: 0.115)
                let edge = Self.stampEdge
                let plate = CGRect(x: Self.stampCenter.x - edge / 2, y: Self.stampCenter.y - edge / 2,
                                   width: edge, height: edge)
                cg.setShadow(offset: CGSize(width: 0, height: 8), blur: 11,
                             color: UIColor.black.withAlphaComponent(0.28).cgColor)
                Self.tint(base, toward: 0, by: 0.32).setFill()
                UIBezierPath(roundedRect: plate.offsetBy(dx: 0, dy: 3), cornerRadius: 41).fill()
            } else {
                pattern.draw(in: cg)
            }
            cg.restoreGState()

            // A narrow reflected edge and soft falloff meet the thicker bottom lip.
            Self.gradient(cg, [UIColor.white.withAlphaComponent(0.40), UIColor.white.withAlphaComponent(0.09),
                               UIColor.white.withAlphaComponent(0), UIColor.black.withAlphaComponent(0.04),
                               UIColor.black.withAlphaComponent(0.18)],
                          stops: [0, 0.035, 0.35, 0.94, 1], from: .zero, to: CGPoint(x: 0, y: 200))
        }
    }

    private static func raisedEmblem(_ glyph: UIImage, base: UIColor, light: UIColor,
                                      format: UIGraphicsImageRendererFormat) -> UIImage {
        let size = CGSize(width: 128, height: 128)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let cg = renderer.cgContext
            let rect = CGRect(x: 6, y: 3, width: 116, height: 116)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 3), blur: 5,
                         color: UIColor.black.withAlphaComponent(0.34).cgColor)
            glyph.withTintColor(Self.tint(base, toward: 0, by: 0.10), renderingMode: .alwaysOriginal)
                .draw(in: rect.offsetBy(dx: 0, dy: 4))
            cg.restoreGState()
            glyph.withTintColor(Self.tint(light, toward: 1, by: 0.42), renderingMode: .alwaysOriginal)
                .draw(in: rect.offsetBy(dx: 0, dy: 2))

            // Tint only the front of the relief, preserving the logo cut-outs.
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            glyph.draw(in: rect)
            cg.setBlendMode(.sourceAtop)
            Self.gradient(cg, [.white, .white, Self.tint(light, toward: 1, by: 0.75)],
                          from: CGPoint(x: 64, y: 14), to: CGPoint(x: 64, y: 110))
            cg.endTransparencyLayer()
        }
    }

    private static func gradient(_ cg: CGContext, _ colors: [UIColor], stops: [CGFloat]? = nil,
                                 from: CGPoint, to: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: colors.map(\.cgColor) as CFArray, locations: stops) else { return }
        cg.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func tint(_ color: UIColor, toward target: CGFloat, by amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return color }
        func mix(_ channel: CGFloat) -> CGFloat { channel + (target - channel) * amount }
        return UIColor(red: mix(r), green: mix(g), blue: mix(b), alpha: 1)
    }
}

private final class WalletCardRim: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
}

public final class MarcoWalletCardView: UIControl {
    private let rim = WalletCardRim()
    private let paper = UIImageView()
    private let titleLabel = UILabel()
    private let monogramLabel = UILabel()
    private let tagLabel = UILabel()
    private let statusLabel = UILabel()
    private let arrow = UIImageView(image: UIImage(systemName: "arrow.up.right"))
    private var brandStamp: MarcoGradientSquircleView?
    private var pattern: MarcoWalletPosterPattern = .editorialMonogram
    private var finish: WalletCardFinish?
    private var tapHandler: (() -> Void)?

    public var cardId: String = ""
    internal var restingTransform3D: CATransform3D = CATransform3DIdentity

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.14
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 5)
        rim.isUserInteractionEnabled = false
        rim.clipsToBounds = true
        rim.layer.cornerCurve = .continuous
        (rim.layer as? CAGradientLayer)?.locations = [0, 0.2, 0.92, 1]
        addSubview(rim)

        paper.clipsToBounds = true
        paper.layer.cornerCurve = .continuous
        paper.layer.borderWidth = 0.65
        paper.layer.borderColor = UIColor.white.withAlphaComponent(0.36).cgColor
        rim.addSubview(paper)
        for label in [titleLabel, monogramLabel, statusLabel, tagLabel] {
            label.adjustsFontSizeToFitWidth = true
            label.baselineAdjustment = .alignCenters
            label.lineBreakMode = .byTruncatingTail
            label.shadowOffset = CGSize(width: 0, height: 1)
            paper.addSubview(label)
        }
        titleLabel.minimumScaleFactor = 0.48
        monogramLabel.minimumScaleFactor = 0.32
        monogramLabel.textAlignment = .center
        tagLabel.minimumScaleFactor = 0.86
        statusLabel.minimumScaleFactor = 0.80
        arrow.contentMode = .scaleAspectFit
        paper.addSubview(arrow)
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func configure(with spec: MarcoWalletCardSpec, onTap: (() -> Void)? = nil) {
        cardId = spec.id
        accessibilityIdentifier = spec.accessibilityIdentifier
        accessibilityLabel = spec.title
        accessibilityValue = [spec.tag, spec.statusText, spec.subtitle].filter { !$0.isEmpty }.joined(separator: "，")
        tapHandler = onTap ?? spec.onTap
        pattern = spec.posterPattern
        titleLabel.text = spec.title
        statusLabel.text = spec.statusText
        tagLabel.text = spec.tag.isEmpty ? spec.subtitle : spec.tag
        monogramLabel.text = (spec.monogramText ?? String(spec.title.prefix(3))).uppercased()
        monogramLabel.isHidden = spec.brandIcon != nil || pattern != .editorialMonogram

        let material = WalletCardFinish.finish(brand: spec.brandIcon, pattern: pattern)
        guard finish !== material else { return }
        finish = material
        paper.image = material.face
        (rim.layer as? CAGradientLayer)?.colors = material.rim
        for label in [titleLabel, monogramLabel, statusLabel, tagLabel] {
            label.textColor = material.ink
            label.shadowColor = spec.brandIcon == nil ? nil : UIColor.black.withAlphaComponent(0.22)
        }
        arrow.tintColor = material.ink

        if let brand = spec.brandIcon {
            let stamp = brandStamp ?? MarcoGradientSquircleView()
            if brandStamp == nil {
                paper.addSubview(stamp)
                brandStamp = stamp
            }
            stamp.configure(colorStart: brand.colorStart, colorEnd: brand.colorEnd,
                            image: material.emblem, iconSize: 128, cornerRadius: 41)
            stamp.layer.borderWidth = 1
            stamp.layer.borderColor = UIColor.white.withAlphaComponent(0.48).cgColor
        } else {
            brandStamp?.removeFromSuperview()
            brandStamp = nil
        }
        setNeedsLayout()
    }

    public func setArrowHidden(_ hidden: Bool) {
        arrow.isHidden = hidden
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        let radius = bounds.width * 0.085
        let lip = bounds.width / WalletCardFinish.size.width
        rim.center = CGPoint(x: bounds.midX, y: bounds.midY)
        rim.bounds = bounds
        rim.layer.cornerRadius = radius
        paper.frame = bounds.inset(by: UIEdgeInsets(top: 1.5 * lip, left: 1.5 * lip,
                                                   bottom: 4.5 * lip, right: 1.5 * lip))
        paper.layer.cornerRadius = radius - 1.5 * lip
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath

        let sx = paper.bounds.width / WalletCardFinish.size.width
        let sy = paper.bounds.height / WalletCardFinish.size.height
        let scale = min(sx, sy)
        let isBrand = brandStamp != nil
        let isType = !isBrand && pattern == .editorialMonogram
        let isWide = isType || (!isBrand && pattern == .arches)
        let textWidth: CGFloat = isBrand ? 162 : (isWide ? 278 : 144)
        titleLabel.font = .systemFont(ofSize: (isBrand ? 32 : 35) * scale, weight: .black)
        titleLabel.frame = CGRect(x: 21 * sx, y: 13 * sy, width: textWidth * sx, height: 45 * sy)
        monogramLabel.font = .systemFont(ofSize: 115 * scale, weight: .black)
        monogramLabel.frame = CGRect(x: 6 * sx, y: 55 * sy, width: 340 * sx, height: 105 * sy)

        let statusY: CGFloat = isType ? 159 : (isWide || isBrand ? 55 : 134)
        let tagX: CGFloat = isWide ? 182 : 21
        let tagY: CGFloat = isWide ? statusY : 158
        statusLabel.font = .systemFont(ofSize: max(12, 16 * scale), weight: .bold)
        statusLabel.frame = CGRect(x: 21 * sx, y: statusY * sy, width: 148 * sx, height: 23 * sy)
        tagLabel.font = .systemFont(ofSize: max(11, 13 * scale), weight: .semibold)
        tagLabel.textAlignment = isWide ? .right : .left
        tagLabel.frame = CGRect(x: tagX * sx, y: tagY * sy, width: 126 * sx, height: 23 * sy)
        arrow.frame = CGRect(x: (tagX + 131) * sx, y: (tagY + 4) * sy, width: 15 * sx, height: 15 * sy)

        if let stamp = brandStamp {
            let edge = WalletCardFinish.stampEdge
            let center = WalletCardFinish.stampCenter
            stamp.bounds = CGRect(x: 0, y: 0, width: edge, height: edge)
            stamp.center = CGPoint(x: center.x * sx, y: center.y * sy)
            stamp.transform = CGAffineTransform(scaleX: sx, y: sy)
        }
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Let the exposed corner of the card underneath receive the touch.
        layer.shadowPath?.contains(point) ?? super.point(inside: point, with: event)
    }

    // Keep the deck's perspective and spring independent of touch tracking and cancellation.
    public override var isHighlighted: Bool {
        didSet {
            let pressed = isHighlighted && !UIAccessibility.isReduceMotionEnabled
            UIView.animate(withDuration: pressed ? 0.10 : 0.18, delay: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
                self.rim.transform = pressed ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
            }
        }
    }

    @objc private func handleTap() {
        MarcoHaptics.selection()
        tapHandler?()
    }
}

// MARK: - Floating Bottom 3-Way Pill Switcher (订阅源 | 直播源 | 网盘)

/// The moving selection clips an inverse copy of the tab labels.
private final class MarcoWalletSegmentStrip: UIView {
    private let selection = UIView()
    private let inverseRow = UIView()
    private var buttons: [UIButton] = []
    private var inverseArtwork: [UIView] = []
    private var selectedIndex = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        selection.isUserInteractionEnabled = false
        selection.accessibilityElementsHidden = true
        selection.clipsToBounds = true
        selection.backgroundColor = .label
        selection.addSubview(inverseRow)
        addSubview(selection)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func addSegment(_ button: UIButton) {
        button.tintColor = .secondaryLabel
        button.setTitleColor(.secondaryLabel, for: .normal)
        insertSubview(button, belowSubview: selection)
        buttons.append(button)

        let inverse = UILabel()
        inverse.text = button.title(for: .normal)
        inverse.font = button.titleLabel?.font
        inverse.adjustsFontForContentSizeCategory = true
        inverse.textColor = .systemBackground
        inverse.textAlignment = .center
        inverseRow.addSubview(inverse)
        inverseArtwork.append(inverse)
    }

    func select(_ index: Int, animated: Bool) {
        guard buttons.indices.contains(index) else { return }
        let changed = selectedIndex != index
        selectedIndex = index
        for (i, button) in buttons.enumerated() {
            button.isSelected = i == index
            button.accessibilityTraits = i == index ? [.button, .selected] : .button
        }
        guard changed else { return }
        positionSelection(animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !buttons.isEmpty else { return }
        let width = bounds.width / CGFloat(buttons.count)
        for i in buttons.indices {
            let frame = CGRect(x: CGFloat(i) * width, y: 0, width: width, height: bounds.height)
            buttons[i].frame = frame
            inverseArtwork[i].frame = frame
        }
        positionSelection(animated: false)
    }

    private func positionSelection(animated: Bool) {
        let cell = buttons[selectedIndex].frame
        guard cell.width > 0, cell.height > 0 else { return }
        let height = cell.height - 6
        let width = cell.width
        let target = CGRect(x: cell.midX - width / 2, y: cell.midY - height / 2, width: width, height: height)
        guard selection.frame != target else { return }
        selection.layer.cornerRadius = height / 2
        let move = {
            self.selection.frame = target
            self.inverseRow.frame = self.bounds.offsetBy(dx: -target.minX, dy: -target.minY)
        }
        if animated {
            UIView.animate(
                withDuration: 0.38, delay: 0, usingSpringWithDamping: 0.82,
                initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState],
                animations: move
            )
        } else {
            move()
        }
    }
}

public final class MarcoFloatingDeckTabBarView: UIView {
    private let segments = MarcoWalletSegmentStrip(frame: .zero)
    public private(set) var selectedTab: MarcoWalletHubTab = .subscriptions
    public var onSelectTab: ((MarcoWalletHubTab) -> Void)?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        accessibilityIdentifier = "marco.wallet.floating_tab_bar"

        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        blur.translatesAutoresizingMaskIntoConstraints = false
        blur.layer.cornerRadius = 25
        blur.clipsToBounds = true
        blur.contentView.backgroundColor = MarcoColors.cardSurface.withAlphaComponent(0.34)
        addSubview(blur)
        blur.contentView.addSubview(segments)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 232),
            heightAnchor.constraint(equalToConstant: 50),
            blur.leadingAnchor.constraint(equalTo: leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: trailingAnchor),
            blur.topAnchor.constraint(equalTo: topAnchor),
            blur.bottomAnchor.constraint(equalTo: bottomAnchor),
            segments.leadingAnchor.constraint(equalTo: blur.contentView.leadingAnchor, constant: 3),
            segments.trailingAnchor.constraint(equalTo: blur.contentView.trailingAnchor, constant: -3),
            segments.topAnchor.constraint(equalTo: blur.contentView.topAnchor),
            segments.bottomAnchor.constraint(equalTo: blur.contentView.bottomAnchor),
        ])

        for tab in MarcoWalletHubTab.allCases {
            let button = UIButton(type: .custom)
            button.accessibilityIdentifier = tab.accessibilityIdentifier
            button.setTitle(tab.title, for: .normal)
            button.titleLabel?.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(
                for: .systemFont(ofSize: 14, weight: .semibold), maximumPointSize: 18
            )
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            button.addAction(UIAction { [weak self] _ in
                guard let self = self, self.selectedTab != tab else { return }
                MarcoHaptics.selection()
                self.setSelectedTab(tab, animated: true)
                self.onSelectTab?(tab)
            }, for: .touchUpInside)
            segments.addSegment(button)
        }
        setSelectedTab(selectedTab, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public func setSelectedTab(_ tab: MarcoWalletHubTab, animated: Bool) {
        selectedTab = tab
        segments.select(tab.rawValue, animated: animated)
    }
}

// MARK: - Z-Sorted Hit-Testing Card Stage

private final class MarcoDeckScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        // A slow drag can begin on an already-highlighted card.
        view is MarcoWalletCardView || super.touchesShouldCancel(in: view)
    }
}

private final class MarcoPhysicalDeckCanvasView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01 else { return nil }
        // Test subviews strictly in descending visual layer zPosition so overlapping cards
        // in Tight Deck & Fanned Stack ALWAYS dispatch taps to the visually frontmost card!
        let sorted = subviews.reversed().filter { !$0.isHidden && $0.alpha > 0.05 }.sorted { lhs, rhs in
            if lhs.layer.zPosition != rhs.layer.zPosition {
                return lhs.layer.zPosition > rhs.layer.zPosition
            }
            return false
        }
        for subview in sorted {
            guard !subview.isHidden, subview.alpha > 0.05 else { continue }
            let converted = convert(point, to: subview)
            if let hit = subview.hitTest(converted, with: event) {
                return hit
            }
        }
        return self.point(inside: point, with: event) ? self : nil
    }
}

// MARK: - Right-Edge Minimalist Vertical Index / Quick-Scrub Rail

private final class MarcoDeckIndexRailView: UIControl {
    private var labels: [UILabel] = []
    private var names: [String] = []
    private var activeIndex = -1
    var onScrubToIndex: ((Int) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isExclusiveTouch = true
        isAccessibilityElement = true
        accessibilityLabel = "卡片索引"
        accessibilityTraits = .adjustable
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(names: [String], activeIndex: Int) {
        isHidden = names.count < 3
        if names != self.names {
            self.names = names
            self.activeIndex = -1
            labels.forEach { $0.removeFromSuperview() }
            let count = min(names.count, 19)
            labels = (0..<count).map { i in
                let index = Int((Double(i * (names.count - 1)) / Double(max(1, count - 1))).rounded())
                let label = UILabel()
                let first = String(names[index].trimmingCharacters(in: .whitespaces).prefix(1))
                let latin = first.applyingTransform(.toLatin, reverse: false) ?? first
                label.text = latin.folding(options: .diacriticInsensitive, locale: .current).prefix(1).uppercased()
                label.font = .systemFont(ofSize: 8, weight: .semibold)
                label.textAlignment = .center
                addSubview(label)
                return label
            }
            setNeedsLayout()
        }
        updateActiveIndex(activeIndex)
    }

    func updateActiveIndex(_ index: Int) {
        guard !names.isEmpty else { return }
        let clamped = min(names.count - 1, max(0, index))
        guard activeIndex != clamped else { return }
        activeIndex = clamped
        accessibilityValue = names[clamped]
        let ratio = Double(clamped) / Double(max(1, names.count - 1))
        let current = Int((ratio * Double(labels.count - 1)).rounded())
        for (i, label) in labels.enumerated() {
            label.textColor = i == current ? .label : .tertiaryLabel
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let spacing = min(13, bounds.height / CGFloat(max(1, labels.count)))
        let top = (bounds.height - CGFloat(labels.count) * spacing) / 2
        for (i, label) in labels.enumerated() {
            label.frame = CGRect(x: 0, y: top + CGFloat(i) * spacing, width: bounds.width, height: spacing)
        }
    }

    override func accessibilityIncrement() { scrub(to: activeIndex + 1) }
    override func accessibilityDecrement() { scrub(to: activeIndex - 1) }

    private func scrub(to index: Int) {
        guard names.indices.contains(index), index != activeIndex else { return }
        MarcoHaptics.selection()
        updateActiveIndex(index)
        onScrubToIndex?(index)
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        handleTouch(touch)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        handleTouch(touch)
        return true
    }

    private func handleTouch(_ touch: UITouch) {
        guard let first = labels.first, let last = labels.last, names.count > 1 else { return }
        let y = touch.location(in: self).y - first.center.y
        let fraction = max(0, min(1, y / max(1, last.center.y - first.center.y)))
        scrub(to: Int((fraction * CGFloat(names.count - 1)).rounded()))
    }
}

// MARK: - Full-Canvas Interactive Physical Card Deck (Pinch-to-Zoom + Shared-Element Detail Dock)

/// The deck, its five arrangements and the detail stage share a single card identity.
public final class MarcoWalletCardStackView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    // Legacy properties retained for source compatibility
    public var collapsedPeekHeight: CGFloat = 54
    public var frontCardHeight: CGFloat = 198
    public var fannedCardSpacing: CGFloat = 14

    /// Top & bottom breathing insets inside the full-canvas scroll viewport (e.g. room for floating 3-way pills).
    public var deckTopInset: CGFloat = 10 {
        didSet { if oldValue != deckTopInset { layoutDeckCards(animated: false) } }
    }
    public var deckBottomInset: CGFloat = 96 {
        didSet { if oldValue != deckBottomInset { layoutDeckCards(animated: false) } }
    }

    /// Host view covering the full screen (typically `viewController.view`) where the seamless
    /// shared-element docked card detail stage mounts. Falls back to `self` if nil.
    public weak var floatingStageHostView: UIView?

    /// Fired whenever pinch-to-zoom or preset changes the active spacing mode / progress.
    public var onSpacingModeChanged: ((MarcoDeckSpacingMode, Double) -> Void)?

    /// Fired when a card smoothly expands into the docked detail view (`true`) or returns to the deck (`false`).
    public var onCardExpansionChanged: ((Bool, String?) -> Void)?

    /// The selected detent. A live pinch interpolates poses until it settles.
    public private(set) var spacingProgress: Double = MarcoPhysicalDeckPhysics.defaultSpacingProgress

    public var currentSpacingMode: MarcoDeckSpacingMode {
        MarcoPhysicalDeckPhysics.mode(for: spacingProgress)
    }

    /// Legacy compatibility property (`true` when spaced out to flat gallery list).
    public var isFanned: Bool {
        currentSpacingMode == .spacedGallery
    }

    /// Currently docked/expanded card ID, or `nil` when browsing the deck.
    public private(set) var liftedCardId: String?

    // Testing inspection hooks
    public var cardCountForTesting: Int { specs.count }
    public var isFloatingCardVisibleForTesting: Bool { activeDetailOverlay != nil }
    public var liftedCardIdForTesting: String? { liftedCardId }
    public var spacingProgressForTesting: Double { spacingProgress }
    public var activeSpacingModeForTesting: MarcoDeckSpacingMode { currentSpacingMode }
    public var cardViewportCenterYsForTesting: [CGFloat] {
        specs.indices.map { (cardViews[$0]?.center.y ?? 0) - scrollView.contentOffset.y }
    }
    public var cardTransformsForTesting: [CATransform3D] {
        specs.indices.map { cardViews[$0]?.layer.transform ?? CATransform3DIdentity }
    }
    public var cardZPositionsForTesting: [CGFloat] {
        specs.indices.map { cardViews[$0]?.layer.zPosition ?? 0 }
    }
    public var isLiftedSourceCardHiddenForTesting: Bool {
        activeLiftedSourceCard?.isHidden == true
    }
    var focalCardIdForTesting: String? {
        guard let index = retainedIndex ?? lastPoses.first(where: \.isFocal)?.index else { return nil }
        return cardViews[index]?.cardId
    }

    // Core canvas views
    private let scrollView = MarcoDeckScrollView()
    private let canvasView = MarcoPhysicalDeckCanvasView()
    private let indexRail = MarcoDeckIndexRailView()

    // Ephemeral pinch HUD pill (floats cleanly at top-center while pinching)
    private let pinchHudPill = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
    private let pinchHudIcon = UIImageView()
    private let pinchHudLabel = UILabel()
    private var pinchHudHideWorkItem: DispatchWorkItem?

    // Pinch gesture state
    private lazy var pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    private var pinch: Pinch?

    private var displayLink: CADisplayLink?
    private var motionStart: CFTimeInterval = 0
    private var startPoses: [MarcoPhysicalDeckCardPose] = []
    private var stretch: Double = 0
    private var adjustingScroll = false
    private var retainedIndex: Int?

    // Backing cards & empty state
    private var specs: [MarcoWalletCardSpec] = []
    // Small wallets keep their cards ready for instant entry into any layout.
    // Larger source lists retain just the current viewport and a pool of reusable faces.
    private var cardViews: [Int: MarcoWalletCardView] = [:]
    private var spareCards: [MarcoWalletCardView] = []
    private var reusesOffscreenCards: Bool { specs.count > 20 }
    private var lastPoses: [MarcoPhysicalDeckCardPose] = []
    private var lastSortedVisibleIndices: [Int] = []
    private var emptyCardView: UIControl?
    private var emptyTapHandler: (() -> Void)?
    private var lastViewportSize: CGSize = .zero
    private var lastCardSize: CGSize = .zero
    private var needsCardSizing = true

    // Seamless Shared-Element Docked Detail Stage
    private var activeDetailOverlay: DockedCardDetailOverlayView?
    private weak var activeLiftedSourceCard: MarcoWalletCardView?
    private var activePutBackCallback: (() -> Void)?
    private weak var activeDetailStageHost: UIView?
    private var isReturningDetail = false
    private var settleInterruptedLayout: (() -> Void)?
    private var returnCompletions: [() -> Void] = []

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        if frame == .zero {
            translatesAutoresizingMaskIntoConstraints = false
        }
        backgroundColor = .clear
        clipsToBounds = false

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.clipsToBounds = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        scrollView.delaysContentTouches = false
        scrollView.panGestureRecognizer.maximumNumberOfTouches = 1
        addSubview(scrollView)

        canvasView.backgroundColor = .clear
        canvasView.clipsToBounds = false
        scrollView.addSubview(canvasView)

        indexRail.accessibilityIdentifier = "marco.wallet.deck.index_rail"
        indexRail.onScrubToIndex = { [weak self] idx in
            self?.scrollToCard(at: idx, animated: false)
        }
        addSubview(indexRail)

        // Ephemeral Pinch Mode HUD Pill
        pinchHudPill.translatesAutoresizingMaskIntoConstraints = false
        pinchHudPill.applyContinuousCorners(16, clipsToBounds: true)
        pinchHudPill.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        pinchHudPill.alpha = 0
        pinchHudPill.isUserInteractionEnabled = false
        addSubview(pinchHudPill)

        let hudStack = UIStackView()
        hudStack.translatesAutoresizingMaskIntoConstraints = false
        hudStack.axis = .horizontal
        hudStack.alignment = .center
        hudStack.spacing = 6
        pinchHudPill.contentView.addSubview(hudStack)

        pinchHudIcon.contentMode = .scaleAspectFit
        pinchHudLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        pinchHudLabel.textColor = MarcoColors.primaryText

        hudStack.addArrangedSubview(pinchHudIcon)
        hudStack.addArrangedSubview(pinchHudLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            indexRail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            indexRail.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -24),
            indexRail.widthAnchor.constraint(equalToConstant: 26),
            indexRail.heightAnchor.constraint(equalTo: heightAnchor, multiplier: 0.5),

            pinchHudPill.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 52),
            pinchHudPill.centerXAnchor.constraint(equalTo: centerXAnchor),
            pinchHudPill.heightAnchor.constraint(equalToConstant: 32),

            hudStack.topAnchor.constraint(equalTo: pinchHudPill.contentView.topAnchor, constant: 6),
            hudStack.leadingAnchor.constraint(equalTo: pinchHudPill.contentView.leadingAnchor, constant: 12),
            hudStack.trailingAnchor.constraint(equalTo: pinchHudPill.contentView.trailingAnchor, constant: -12),
            hudStack.bottomAnchor.constraint(equalTo: pinchHudPill.contentView.bottomAnchor, constant: -6),
        ])

        pinchGesture.delegate = self
        addGestureRecognizer(pinchGesture)
    }

    // MARK: - Public Data & Spacing API

    public func setCards(
        _ newSpecs: [MarcoWalletCardSpec],
        emptyState: (icon: String, title: String, subtitle: String, onTap: (() -> Void)?)? = nil,
        animatedTransition: Bool = false
    ) {
        // Keep active docked detail alive and live-updated if its card still exists
        if let activeId = liftedCardId {
            if let updatedSpec = newSpecs.first(where: { $0.id == activeId }) {
                activeDetailOverlay?.updateHeader(with: updatedSpec)
            } else {
                putBackLiftedCard(animated: false)
            }
        }

        let oldIndex = retainedIndex ?? lastPoses.first(where: \.isFocal)?.index ?? 0
        let previousId = specs.indices.contains(oldIndex) ? specs[oldIndex].id : nil
        let sameOrder = specs.elementsEqual(newSpecs, by: { $0.id == $1.id })
        // A status refresh must not restart a spring, cancel a pinch, or change
        // the user's reading position. Update the mounted artwork in place.
        if sameOrder && !newSpecs.isEmpty {
            specs = newSpecs
            for (i, card) in cardViews { configure(card, at: i) }
            indexRail.configure(names: newSpecs.map(\.title), activeIndex: oldIndex)
            return
        }
        var reusable: [String: MarcoWalletCardView] = [:]
        for card in cardViews.values {
            reusable.updateValue(card, forKey: card.cardId)?.removeFromSuperview()
        }
        specs = newSpecs
        needsCardSizing = true
        stopMotion()
        cardViews.removeAll()
        emptyCardView?.removeFromSuperview()
        emptyCardView = nil
        emptyTapHandler = nil

        if newSpecs.isEmpty {
            for view in reusable.values { view.removeFromSuperview() }
            lastPoses = []
            retainedIndex = nil
            indexRail.configure(names: [], activeIndex: 0)
            if let empty = emptyState {
                buildEmptyStateCard(
                    icon: empty.icon,
                    title: empty.title,
                    subtitle: empty.subtitle,
                    onTap: empty.onTap
                )
            }
            scrollView.setContentOffset(.zero, animated: false)
            layoutDeckCards(animated: false)
            return
        }

        for (i, spec) in newSpecs.enumerated() {
            guard !reusesOffscreenCards || spec.id == liftedCardId || reusable[spec.id] != nil else { continue }
            let card = reusable.removeValue(forKey: spec.id) ?? spareCards.popLast() ?? MarcoWalletCardView()
            card.alpha = 0
            configure(card, at: i)
            if card.superview == nil { canvasView.addSubview(card) }
            cardViews[i] = card
        }
        for view in reusable.values { view.removeFromSuperview() }
        retainedIndex = specs.firstIndex { $0.id == (liftedCardId ?? previousId) }
        lastSortedVisibleIndices = []
        indexRail.configure(names: newSpecs.map(\.title), activeIndex: retainedIndex ?? 0)
        layoutDeckCards(animated: animatedTransition, offset: CGFloat(retainedIndex ?? 0) * cardStride, entering: true)
    }

    private func configure(_ card: MarcoWalletCardView, at index: Int) {
        let spec = specs[index]
        card.configure(with: spec) { [weak self, id = spec.id] in
            self?.handleCardTapped(specId: id)
        }
        if spec.id == liftedCardId {
            activeLiftedSourceCard = card
            card.isHidden = activeDetailOverlay != nil
        } else if card.isHidden {
            card.isHidden = false
        }
    }

    private func cardView(at index: Int) -> MarcoWalletCardView {
        if let existing = cardViews[index] { return existing }
        let card = spareCards.popLast() ?? MarcoWalletCardView()
        card.isHidden = false
        configure(card, at: index)
        canvasView.addSubview(card)
        cardViews[index] = card
        return card
    }

    var mountedCardCountForTesting: Int { cardViews.count }

    public func resetScrollToTop(animated: Bool = false) {
        retainedIndex = nil
        scrollView.setContentOffset(.zero, animated: animated && !UIAccessibility.isReduceMotionEnabled)
        if !animated || UIAccessibility.isReduceMotionEnabled { layoutDeckCards(animated: false, offset: 0) }
    }

    public func setSpacingMode(_ mode: MarcoDeckSpacingMode, animated: Bool, showHud: Bool = false) {
        setSpacingProgress(mode.presetProgress, animated: animated, showHud: showHud)
    }

    public func setSpacingProgress(_ progress: Double, animated: Bool, showHud: Bool = false) {
        let oldMode = currentSpacingMode
        let index = retainedIndex ?? lastPoses.first(where: \.isFocal)?.index ?? 0
        retainedIndex = index
        spacingProgress = MarcoPhysicalDeckPhysics.clamp(progress, min: 0, max: 1)
        layoutDeckCards(animated: animated, offset: CGFloat(index) * cardStride)
        if oldMode != currentSpacingMode {
            onSpacingModeChanged?(currentSpacingMode, spacingProgress)
        }
        if showHud { showPinchHud(for: currentSpacingMode, autoHide: true) }
    }

    /// Legacy compatibility API: `true` expands to `.spacedGallery`, `false` returns to `.fannedStack`.
    public func setFanned(_ fanned: Bool, animated: Bool) {
        setSpacingMode(fanned ? .spacedGallery : .fannedStack, animated: animated, showHud: false)
    }

    public func scrollToCard(at index: Int, animated: Bool) {
        guard !specs.isEmpty else { return }
        let clampedIdx = max(0, min(specs.count - 1, index))
        retainedIndex = clampedIdx
        let y = CGFloat(clampedIdx) * cardStride
        if isFocusedLayout || !animated || UIAccessibility.isReduceMotionEnabled {
            layoutDeckCards(animated: animated, offset: y)
        } else {
            let limit = max(0, scrollView.contentSize.height - bounds.height)
            scrollView.setContentOffset(CGPoint(x: 0, y: min(limit, y)), animated: true)
        }
    }

    /// Programmatically dock & expand a card by ID into the seamless shared-element detail stage.
    @discardableResult
    public func liftCard(withId id: String, animated: Bool) -> Bool {
        if liftedCardId == id { return true }
        if activeDetailOverlay != nil { putBackLiftedCard(animated: false) }
        guard let idx = specs.firstIndex(where: { $0.id == id }) else {
            return false
        }
        let spec = specs[idx]
        guard spec.expandedBodyBuilder != nil else {
            spec.onTap()
            return false
        }
        // Search and linked live sources may open a card beyond the visible stack.
        let pose = lastPoses.first { $0.index == idx }
        if isFocusedLayout || (pose?.alpha ?? 0) < 0.99 ||
            (pose?.viewportCenterY ?? 0) > Double(bounds.height - deckBottomInset) {
            scrollToCard(at: idx, animated: false)
        }
        presentDockedDetail(for: spec, sourceCard: cardView(at: idx), animated: animated)
        return liftedCardId == id
    }

    /// Smoothly returns the lifted hero card back to its resting slot in the deck.
    /// Keeps the hero opaque throughout flight while hiding the duplicate source card,
    /// then cross-melts during the final 130ms settle so partially covered cards never pop in Z.
    public func putBackLiftedCard(animated: Bool, completion: (() -> Void)? = nil) {
        guard let overlay = activeDetailOverlay else {
            completion?()
            return
        }
        if let completion { returnCompletions.append(completion) }
        if isReturningDetail && animated { return }
        isReturningDetail = true
        settleInterruptedLayout?()
        settleInterruptedLayout = nil
        let callback = activePutBackCallback
        let finish = { [weak self] in
            guard let self, self.activeDetailOverlay === overlay else { return }
            self.activeLiftedSourceCard?.isHidden = false
            overlay.removeFromSuperview()
            self.activeDetailOverlay = nil
            self.activeLiftedSourceCard = nil
            self.activePutBackCallback = nil
            self.activeDetailStageHost = nil
            self.liftedCardId = nil
            self.isReturningDetail = false
            self.scrollView.isScrollEnabled = true
            self.onCardExpansionChanged?(false, nil)
            let completions = self.returnCompletions
            self.returnCompletions.removeAll()
            callback?()
            completions.forEach { $0() }
        }

        guard animated, !UIAccessibility.isReduceMotionEnabled,
              let card = activeLiftedSourceCard, card.window != nil,
              card.superview === canvasView, activeDetailStageHost != nil else {
            finish()
            return
        }
        let center = canvasView.convert(card.center, to: overlay)
        overlay.prepareForDismissAnimation()
        UIView.animate(
            withDuration: 0.16, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]
        ) {
            overlay.animateDetailChromeOut()
        }
        UIView.animate(
            withDuration: 0.28, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]
        ) {
            overlay.animateBackdropOut()
        }
        UIView.animate(
            withDuration: 0.38, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0.24,
            options: [.beginFromCurrentState, .allowUserInteraction]
        ) {
            overlay.morphHeroCard(toCenter: center, size: card.bounds.size, transform3D: card.restingTransform3D)
        } completion: { _ in
            finish()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { [weak self, weak overlay, weak card] in
            guard let self, let overlay, self.activeDetailOverlay === overlay else { return }
            card?.isHidden = false
            UIView.animate(withDuration: 0.13, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                overlay.fadeHeroForDeckSettle()
            }
        }
    }

    public func tapBlankSpaceToPutBackForTesting(animated: Bool = false) {
        guard let overlay = activeDetailOverlay, overlay.isBlankSpace(overlay.hitTest(
            CGPoint(x: 2, y: overlay.bounds.midY), with: nil
        )) else { return }
        putBackLiftedCard(animated: animated)
    }

    public func refreshFloatingCardLayout(animated: Bool = true) {
        activeDetailOverlay?.refreshDetailContentLayout(animated: animated)
    }

    // MARK: - Interactive Continuous Pinch Spacing

    private struct Pinch {
        let startMode: MarcoDeckSpacingMode
        let startLinearProgress: Double
        let startPoses: [MarcoPhysicalDeckCardPose]
        let anchorY: Double
        let startOffset: CGFloat
        var liveLinearProgress: Double
        var liveOffset: CGFloat
        var candidateMode: MarcoDeckSpacingMode
        var committed = false
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            beginPinch(at: recognizer.location(in: self).y)
        case .changed:
            updatePinch(scale: Double(recognizer.scale))
        case .ended, .cancelled, .failed:
            finishPinch(cancelled: recognizer.state != .ended)
        default:
            break
        }
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === pinchGesture && otherGestureRecognizer === scrollView.panGestureRecognizer
    }

    private func beginPinch(at y: CGFloat) {
        guard activeDetailOverlay == nil, specs.count > 1, !lastPoses.isEmpty else { return }
        stopMotion()
        adjustingScroll = true
        scrollView.panGestureRecognizer.isEnabled = false
        scrollView.setContentOffset(scrollView.contentOffset, animated: false)
        scrollView.panGestureRecognizer.isEnabled = true
        adjustingScroll = false

        let mode = currentSpacingMode
        let linearStart = mode.isLinearStack ? spacingProgress : MarcoDeckSpacingMode.fannedStack.presetProgress
        pinch = Pinch(
            startMode: mode,
            startLinearProgress: linearStart,
            startPoses: lastPoses,
            anchorY: Double(y),
            startOffset: scrollView.contentOffset.y,
            liveLinearProgress: linearStart,
            liveOffset: scrollView.contentOffset.y,
            candidateMode: mode
        )
        showPinchHud(for: mode, autoHide: false)
    }

    private func updatePinch(scale: Double) {
        guard var gesture = pinch else { return }
        let cardHeight = Double(resolvedCardSize().height)

        if gesture.startMode.isLinearStack {
            // Direct 1:1 continuous scrubbing across the full [紧凑 <-> 层叠 <-> 舒展] continuum
            let liveProgress = MarcoPhysicalDeckPhysics.continuousLinearPinchProgress(
                from: gesture.startLinearProgress,
                scale: scale
            )
            let liveOffset = CGFloat(MarcoPhysicalDeckPhysics.adjustedScrollOffsetForLinearPinch(
                oldLinearProgress: gesture.startLinearProgress,
                newLinearProgress: liveProgress,
                oldOffset: Double(gesture.startOffset),
                cardCount: specs.count,
                cardHeight: cardHeight,
                viewportHeight: Double(bounds.height),
                topInset: Double(deckTopInset),
                bottomInset: Double(deckBottomInset),
                anchorViewportY: gesture.anchorY
            ))
            let resolved = MarcoPhysicalDeckPhysics.resolvedPinchTargetMode(
                from: gesture.startMode,
                liveLinearProgress: liveProgress,
                scale: scale,
                committed: gesture.committed
            )
            gesture.liveLinearProgress = liveProgress
            gesture.liveOffset = liveOffset
            if resolved != gesture.candidateMode {
                gesture.candidateMode = resolved
                gesture.committed = resolved != gesture.startMode
                MarcoHaptics.selection()
                showPinchHud(for: resolved, autoHide: false)
            }
            pinch = gesture
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            let poses = MarcoPhysicalDeckPhysics.layoutLinearStackCards(
                cardCount: specs.count,
                linearProgress: liveProgress,
                scrollOffset: Double(liveOffset),
                cardHeight: cardHeight,
                viewportHeight: Double(bounds.height),
                topInset: Double(deckTopInset),
                bottomInset: Double(deckBottomInset),
                stretch: 0,
                visibleOnly: true
            )
            display(poses)
        } else {
            // Pinching from `.scattered` gathers smoothly into `.spacedGallery` or `.tightDeck`
            let target = MarcoPhysicalDeckPhysics.pinchTarget(from: .scattered, expanding: scale >= 1)
            let fraction = MarcoPhysicalDeckPhysics.pinchFraction(scale: scale)
            let targetOffset = CGFloat(MarcoPhysicalDeckPhysics.adjustedScrollOffsetForPinch(
                oldProgress: spacingProgress,
                newProgress: target.presetProgress,
                oldOffset: Double(gesture.startOffset),
                cardCount: specs.count,
                cardHeight: cardHeight,
                viewportHeight: Double(bounds.height),
                topInset: Double(deckTopInset),
                bottomInset: Double(deckBottomInset),
                anchorViewportY: gesture.anchorY
            ))
            let willCommit = fraction >= (gesture.committed ? 0.36 : 0.48)
            let resolved = willCommit ? target : .scattered
            gesture.liveLinearProgress = target.presetProgress
            gesture.liveOffset = targetOffset
            if resolved != gesture.candidateMode {
                gesture.candidateMode = resolved
                gesture.committed = willCommit
                MarcoHaptics.selection()
                showPinchHud(for: resolved, autoHide: false)
            }
            pinch = gesture
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            let endPoses = computedPoses(progress: target.presetProgress, offset: targetOffset)
            let poses = blendPoses(from: gesture.startPoses, to: endPoses) { from, to in
                MarcoPhysicalDeckPhysics.interpolate(from: from, to: to, fraction: fraction, cardHeight: cardHeight)
            }
            display(poses)
        }
    }

    private func finishPinch(cancelled: Bool) {
        guard let gesture = pinch else { return }
        pinch = nil
        let target = cancelled ? gesture.startMode : gesture.candidateMode
        let changed = target != gesture.startMode
        let cardHeight = Double(resolvedCardSize().height)
        let finalOffset: CGFloat
        if changed {
            if gesture.startMode.isLinearStack {
                finalOffset = CGFloat(MarcoPhysicalDeckPhysics.adjustedScrollOffsetForLinearPinch(
                    oldLinearProgress: gesture.liveLinearProgress,
                    newLinearProgress: target.presetProgress,
                    oldOffset: Double(gesture.liveOffset),
                    cardCount: specs.count,
                    cardHeight: cardHeight,
                    viewportHeight: Double(bounds.height),
                    topInset: Double(deckTopInset),
                    bottomInset: Double(deckBottomInset),
                    anchorViewportY: gesture.anchorY
                ))
            } else {
                finalOffset = gesture.liveOffset
            }
            spacingProgress = target.presetProgress
            retainedIndex = nil
            onSpacingModeChanged?(target, spacingProgress)
        } else {
            finalOffset = gesture.startOffset
        }
        layoutDeckCards(animated: true, offset: finalOffset)
        showPinchHud(for: target, autoHide: true)
    }

    func pinchForTesting(scale: Double, at y: CGFloat, cancelled: Bool = false) {
        beginPinch(at: y)
        updatePinch(scale: scale)
        finishPinch(cancelled: cancelled)
    }

    private func showPinchHud(for mode: MarcoDeckSpacingMode, autoHide: Bool) {
        pinchHudHideWorkItem?.cancel()
        pinchHudIcon.image = MarcoSymbols.image(
            mode.symbolName,
            pointSize: 13,
            weight: .semibold,
            hierarchicalColor: MarcoColors.primaryText
        )
        pinchHudLabel.text = mode.displayTitle
        if pinchHudPill.alpha < 0.99 {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.pinchHudPill.alpha = 1.0
            }
        }
        if autoHide {
            let item = DispatchWorkItem { [weak self] in
                UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
                    self?.pinchHudPill.alpha = 0.0
                }
            }
            pinchHudHideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: item)
        }
    }

    // MARK: - Layout & real-time scroll physics

    public override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastViewportSize {
            let index = retainedIndex ?? lastPoses.first(where: \.isFocal)?.index ?? 0
            lastViewportSize = bounds.size
            layoutDeckCards(animated: false, offset: CGFloat(index) * cardStride)
        }
        if let overlay = activeDetailOverlay, let host = activeDetailStageHost {
            overlay.frame = host.bounds
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopMotion()
            putBackLiftedCard(animated: false)
            applyComputedPosesToCards()
        }
    }

    private var showsIndexRail: Bool {
        currentSpacingMode != .scattered
    }

    /// Only `.scattered` centers one upright card at a time; all stack modes
    /// (`.tightDeck`, `.fannedStack`, `.spacedGallery`) use silky continuous UIScrollView momentum.
    private var isFocusedLayout: Bool {
        currentSpacingMode == .scattered
    }

    private var cardStride: CGFloat {
        CGFloat(MarcoPhysicalDeckPhysics.scrollStride(
            for: spacingProgress, cardHeight: Double(resolvedCardSize().height)
        ))
    }

    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard pinch == nil else { return }
        retainedIndex = nil
        if !isFocusedLayout && !UIAccessibility.isReduceMotionEnabled {
            startDisplayLink()
        }
    }

    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !adjustingScroll, activeDetailOverlay == nil, displayLink == nil, pinch == nil else { return }
        applyComputedPosesToCards()
    }

    public func scrollViewWillEndDragging(
        _ scrollView: UIScrollView, withVelocity velocity: CGPoint,
        targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        guard isFocusedLayout, !specs.isEmpty else { return }
        let stride = cardStride
        let projected = (targetContentOffset.pointee.y / stride).rounded()
        targetContentOffset.pointee.y = max(0, min(CGFloat(specs.count - 1), projected)) * stride
    }

    private func resolvedCardSize() -> CGSize {
        let width = bounds.width > 1 ? bounds.width : UIScreen.main.bounds.width
        let available = bounds.height - deckTopInset - deckBottomInset
        let aspect = CGFloat(MarcoPhysicalDeckPhysics.aspectRatio)
        let maxWidth: CGFloat = available > 1 ? max(238, available * aspect) : 500
        let cardWidth = min(500, maxWidth, width * 0.84)
        return CGSize(width: cardWidth, height: cardWidth / aspect)
    }

    /// Take a snapshot in viewport space *before* mutating contentSize or offset.
    /// Both changes can synchronously call scrollViewDidScroll.
    private func layoutDeckCards(animated: Bool, offset: CGFloat? = nil, entering: Bool = false) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let cardSize = resolvedCardSize()
        if cardSize != lastCardSize || needsCardSizing {
            lastCardSize = cardSize
            needsCardSizing = false
            for card in cardViews.values {
                card.bounds = CGRect(origin: .zero, size: cardSize)
                card.layoutIfNeeded()
            }
        }
        let height = CGFloat(MarcoPhysicalDeckPhysics.contentHeight(
            cardCount: specs.count, spacingProgress: spacingProgress,
            cardHeight: Double(cardSize.height), viewportHeight: Double(bounds.height),
            topInset: Double(deckTopInset), bottomInset: Double(deckBottomInset)
        ))
        let y = min(max(0, offset ?? scrollView.contentOffset.y), max(0, height - bounds.height))
        let snapshotBeforeStop = lastPoses
        adjustingScroll = true
        scrollView.decelerationRate = isFocusedLayout ? .fast : .normal
        scrollView.contentSize = CGSize(width: bounds.width, height: height)
        canvasView.frame = CGRect(origin: .zero, size: scrollView.contentSize)
        scrollView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
        adjustingScroll = false

        stopMotion()
        if let empty = emptyCardView {
            let width = min(bounds.width - 40, 440)
            empty.frame = CGRect(x: (bounds.width - width) / 2, y: deckTopInset, width: width, height: 196)
            return
        }
        let canAnimate = animated && window != nil && !UIAccessibility.isReduceMotionEnabled
        let hidesRail = !showsIndexRail
        indexRail.isUserInteractionEnabled = !hidesRail
        UIView.animate(withDuration: canAnimate ? 0.18 : 0, delay: 0, options: .beginFromCurrentState) {
            self.indexRail.alpha = hidesRail ? 0 : 1
        }
        if canAnimate && !specs.isEmpty && activeDetailOverlay == nil {
            if entering {
                startPoses = computedPoses().map { pose in
                    var initial = pose
                    initial.viewportCenterY += Double(cardSize.height) * 0.18
                    initial.scale *= 0.94
                    initial.alpha = 0
                    return initial
                }
            } else {
                startPoses = snapshotBeforeStop
            }
            if !startPoses.isEmpty {
                motionStart = CACurrentMediaTime()
                startDisplayLink()
            }
        }
        applyComputedPosesToCards()
    }

    private func computedPoses(progress: Double? = nil, offset: CGFloat? = nil) -> [MarcoPhysicalDeckCardPose] {
        MarcoPhysicalDeckPhysics.layoutCards(
            cardCount: specs.count, spacingProgress: progress ?? spacingProgress,
            scrollOffset: Double(offset ?? scrollView.contentOffset.y), cardHeight: Double(resolvedCardSize().height),
            viewportHeight: Double(bounds.height), topInset: Double(deckTopInset),
            bottomInset: Double(deckBottomInset), stretch: stretch, visibleOnly: true
        )
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(stepMotion(_:)))
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        }
        displayLink = link
        link.add(to: .main, forMode: .common)
    }

    private func stopMotion() {
        if pinch != nil {
            pinch = nil
            pinchHudPill.alpha = 0
        }
        displayLink?.invalidate()
        displayLink = nil
        startPoses.removeAll()
        stretch = 0
    }

    @objc private func stepMotion(_ link: CADisplayLink) {
        let draggingList = scrollView.isDragging && !isFocusedLayout
        let velocity = draggingList ? abs(scrollView.panGestureRecognizer.velocity(in: self).y) : 0
        let target = min(1, Double(velocity) / 1400)
        let dt = max(0, link.targetTimestamp - link.timestamp)
        stretch += (target - stretch) * (1 - exp(-dt * (draggingList ? 16 : 11)))
        if link.timestamp - motionStart >= 0.64 { startPoses.removeAll() }
        if UIAccessibility.isReduceMotionEnabled || (!draggingList && stretch < 0.001 && startPoses.isEmpty) {
            stopMotion()
        }
        applyComputedPosesToCards()
    }

    /// Merge the two ordered visible windows by absolute index.
    private func blendPoses(
        from start: [MarcoPhysicalDeckCardPose], to end: [MarcoPhysicalDeckCardPose],
        blend: (MarcoPhysicalDeckCardPose, MarcoPhysicalDeckCardPose) -> MarcoPhysicalDeckCardPose
    ) -> [MarcoPhysicalDeckCardPose] {
        var a = 0, b = 0
        var output: [MarcoPhysicalDeckCardPose] = []
        output.reserveCapacity(max(start.count, end.count))
        func faded(_ pose: MarcoPhysicalDeckCardPose) -> MarcoPhysicalDeckCardPose {
            var copy = pose
            copy.alpha = 0
            copy.scale *= 0.92
            copy.isFocal = false
            return copy
        }
        while a < start.count || b < end.count {
            if b == end.count || (a < start.count && start[a].index < end[b].index) {
                output.append(blend(start[a], faded(start[a])))
                a += 1
            } else if a == start.count || end[b].index < start[a].index {
                output.append(blend(faded(end[b]), end[b]))
                b += 1
            } else {
                output.append(blend(start[a], end[b]))
                a += 1
                b += 1
            }
        }
        return output
    }

    private func applyComputedPosesToCards() {
        guard !specs.isEmpty, bounds.width > 1, bounds.height > 1, pinch == nil else { return }
        let target = computedPoses()
        guard !startPoses.isEmpty else {
            display(target)
            return
        }
        let h = Double(resolvedCardSize().height)
        let focal = target.first(where: \.isFocal)?.index ?? 0
        let elapsed = CACurrentMediaTime() - motionStart
        let scattering = currentSpacingMode == .scattered
        let poses = blendPoses(from: startPoses, to: target) { start, end in
            MarcoPhysicalDeckPhysics.transition(
                from: start, to: end, elapsed: elapsed,
                delay: min(0.075, Double(abs(end.index - focal)) * 0.010),
                scattering: scattering, cardHeight: h
            )
        }
        display(poses)
    }

    private func display(_ poses: [MarcoPhysicalDeckCardPose]) {
        let cardSize = resolvedCardSize()
        let scrollY = scrollView.contentOffset.y
        let isDark = traitCollection.userInterfaceStyle == .dark
        let visible = Set(poses.map(\.index))
        for (index, card) in cardViews where !visible.contains(index) {
            if card.alpha != 0 { card.alpha = 0 }
            guard reusesOffscreenCards, card !== activeLiftedSourceCard else { continue }
            card.isHidden = false
            card.removeFromSuperview()
            cardViews.removeValue(forKey: index)
            if spareCards.count < 20 { spareCards.append(card) }
            lastSortedVisibleIndices = []
        }

        for pose in poses {
            let card = cardView(at: pose.index)
            if card.bounds.size != cardSize {
                card.bounds = CGRect(origin: .zero, size: cardSize)
                card.layoutIfNeeded()
            }
            card.center = CGPoint(
                x: bounds.midX + CGFloat(pose.offsetX),
                y: scrollY + CGFloat(pose.viewportCenterY)
            )
            var transform = CATransform3DIdentity
            if abs(pose.rotationXRadians) > 0.0005 || abs(pose.rotationYRadians) > 0.0005 {
                transform.m34 = -1 / (cardSize.width * 2.4)
            }
            if abs(pose.rotationZRadians) > 0.0001 {
                transform = CATransform3DRotate(transform, CGFloat(pose.rotationZRadians), 0, 0, 1)
            }
            if abs(pose.rotationYRadians) > 0.0001 {
                transform = CATransform3DRotate(transform, CGFloat(pose.rotationYRadians), 0, 1, 0)
            }
            if abs(pose.rotationXRadians) > 0.0001 {
                transform = CATransform3DRotate(transform, CGFloat(pose.rotationXRadians), 1, 0, 0)
            }
            transform = CATransform3DScale(transform, CGFloat(pose.scale), CGFloat(pose.scale), 1)
            card.restingTransform3D = transform
            card.layer.transform = transform
            card.layer.zPosition = CGFloat(pose.zPosition)
            card.layer.shadowOpacity = Float(pose.shadowOpacity) * (isDark ? 1.65 : 1)
            card.alpha = CGFloat(pose.alpha)
        }

        // Keep UIKit subview hierarchy strictly aligned with ascending zPosition so both
        // painter's order and touch hit-testing match Core Animation depth without Z-conflicts.
        let sortedIndices = poses.sorted {
            if $0.zPosition == $1.zPosition { return $0.index < $1.index }
            return $0.zPosition < $1.zPosition
        }.map(\.index)
        if sortedIndices != lastSortedVisibleIndices {
            for idx in sortedIndices {
                if let card = cardViews[idx] {
                    canvasView.bringSubviewToFront(card)
                }
            }
            lastSortedVisibleIndices = sortedIndices
        }

        lastPoses = poses
        indexRail.updateActiveIndex(retainedIndex ?? poses.first(where: \.isFocal)?.index ?? 0)
    }

    // MARK: - Seamless Shared-Element Card Tap -> Top-Docked Detail Stage

    private func handleCardTapped(specId: String) {
        guard pinch == nil, activeDetailOverlay == nil,
              let idx = cardViews.first(where: { $0.value.cardId == specId })?.key,
              let card = cardViews[idx]
        else {
            return
        }
        let spec = specs[idx]
        guard spec.expandedBodyBuilder != nil else {
            spec.onTap()
            return
        }
        presentDockedDetail(for: spec, sourceCard: card, animated: true)
    }

    private func resolvedStageHost() -> UIView {
        if let custom = floatingStageHostView, custom.bounds.width > 1, custom.bounds.height > 1 {
            return custom
        }
        var ancestor: UIView? = superview
        var deepestValid: UIView = self
        while let current = ancestor {
            if current.bounds.width > 1, current.bounds.height > 1 {
                deepestValid = current
            }
            if current is UIWindow { break }
            ancestor = current.superview
        }
        return deepestValid
    }

    private func presentDockedDetail(
        for spec: MarcoWalletCardSpec, sourceCard: MarcoWalletCardView, animated: Bool
    ) {
        guard activeDetailOverlay == nil, let bodyBuilder = spec.expandedBodyBuilder else { return }
        let host = resolvedStageHost()
        host.layoutIfNeeded()
        // Freeze the visible pose first, including a tap in the middle of a spring.
        let center = canvasView.convert(sourceCard.center, to: host)
        let transform = sourceCard.restingTransform3D
        let size = sourceCard.bounds.size
        let settleDeck = displayLink != nil || scrollView.isDecelerating
        stopMotion()
        adjustingScroll = true
        scrollView.isScrollEnabled = false
        adjustingScroll = false

        let overlay = DockedCardDetailOverlayView(spec: spec) { [weak self] in
            self?.putBackLiftedCard(animated: true)
        }
        overlay.frame = host.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        activeDetailOverlay = overlay
        activeLiftedSourceCard = sourceCard
        activePutBackCallback = spec.onPutBack
        activeDetailStageHost = host
        liftedCardId = spec.id
        // Hide the backing deck card while the shared-element hero card is lifted so two copies never overlap!
        sourceCard.isHidden = true
        host.addSubview(overlay)
        // Build & lay out detail controls up-front before starting the spring so zero main-thread layout stalls mid-flight.
        overlay.installBody(bodyBuilder())
        onCardExpansionChanged?(true, spec.id)
        spec.onTap()

        settleInterruptedLayout = { [weak self] in
            guard let self, settleDeck else { return }
            var offset = self.scrollView.contentOffset.y
            if self.isFocusedLayout {
                offset = (offset / self.cardStride).rounded() * self.cardStride
            }
            self.layoutDeckCards(animated: false, offset: offset)
        }

        guard animated, !UIAccessibility.isReduceMotionEnabled, host.window != nil else {
            settleInterruptedLayout?()
            settleInterruptedLayout = nil
            overlay.snapToPresentedState()
            return
        }

        settleInterruptedLayout?()
        settleInterruptedLayout = nil
        overlay.prepareForPresentAnimation(startCenter: center, startSize: size, startTransform3D: transform)
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            overlay.animateBackdropIn()
        }
        UIView.animate(
            withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0.35,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            overlay.animateHeroCardToDockedState()
        } completion: { [weak self, weak overlay] _ in
            guard let self, let overlay, self.activeDetailOverlay === overlay, !self.isReturningDetail else { return }
            overlay.finishEntrance()
        }
        UIView.animate(
            withDuration: 0.34, delay: 0.05, usingSpringWithDamping: 0.88, initialSpringVelocity: 0.2,
            options: [.allowUserInteraction, .beginFromCurrentState]
        ) {
            overlay.animateDetailChromeIn()
        }
    }

    // MARK: - Empty State Studio Pass Card

    private func buildEmptyStateCard(
        icon: String,
        title: String,
        subtitle: String,
        onTap: (() -> Void)?
    ) {
        emptyTapHandler = onTap
        let card = UIControl()
        card.backgroundColor = MarcoColors.cardSurface
        card.applyContinuousCorners(22)
        card.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        if onTap != nil {
            card.addTarget(self, action: #selector(handleEmptyCardTap), for: .touchUpInside)
        }

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.isUserInteractionEnabled = false
        card.addSubview(stack)

        let iconWrap = UIView()
        iconWrap.translatesAutoresizingMaskIntoConstraints = false
        iconWrap.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
        iconWrap.applyContinuousCorners(16)
        iconWrap.widthAnchor.constraint(equalToConstant: 48).isActive = true
        iconWrap.heightAnchor.constraint(equalToConstant: 48).isActive = true

        let iconView = UIImageView(image: MarcoSymbols.image(
            icon,
            pointSize: 22,
            weight: .semibold,
            hierarchicalColor: MarcoColors.accentTint
        ))
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconWrap.addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: iconWrap.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconWrap.centerYAnchor),
        ])

        let titleLbl = UILabel()
        titleLbl.text = title
        titleLbl.font = UIFont.systemFont(ofSize: 16.5, weight: .bold)
        titleLbl.textColor = MarcoColors.primaryText
        titleLbl.textAlignment = .center

        let subLbl = UILabel()
        subLbl.text = subtitle
        subLbl.font = MarcoTypography.caption
        subLbl.textColor = MarcoColors.secondaryText
        subLbl.textAlignment = .center
        subLbl.numberOfLines = 3

        stack.addArrangedSubview(iconWrap)
        stack.addArrangedSubview(titleLbl)
        stack.addArrangedSubview(subLbl)

        if onTap != nil {
            let cta = UILabel()
            cta.text = "  + 立即添加  "
            cta.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            cta.textColor = MarcoColors.accentTint
            cta.backgroundColor = MarcoColors.accentTint.withAlphaComponent(0.12)
            cta.applyContinuousCorners(12)
            cta.heightAnchor.constraint(equalToConstant: 26).isActive = true
            stack.addArrangedSubview(cta)
        }

        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
        ])

        canvasView.addSubview(card)
        emptyCardView = card
    }

    @objc private func handleEmptyCardTap() {
        MarcoHaptics.selection()
        emptyTapHandler?()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            emptyCardView?.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            pinchHudPill.applyHairlineBorder(color: MarcoColors.hairlineBorder)
            applyComputedPosesToCards()
        }
    }
}

// MARK: - Docked detail

private final class DockedCardDetailOverlayView: UIView, UIGestureRecognizerDelegate {
    private let backgroundView = UIView()
    private let scrollView = MarcoDeckScrollView()
    private let backButton = UIButton(type: .system)
    private let heroCardView = MarcoWalletCardView()
    private let detailContentContainer = UIView()
    private let detailStack = UIStackView()
    private let identityTitleLabel = UILabel()
    private let identitySubtitleLabel = UILabel()
    private let dismissPanGesture = UIPanGestureRecognizer()

    private let onDismissRequested: () -> Void

    init(
        spec: MarcoWalletCardSpec,
        onDismissRequested: @escaping () -> Void
    ) {
        self.onDismissRequested = onDismissRequested
        super.init(frame: .zero)
        setup(spec: spec)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(spec: MarcoWalletCardSpec) {
        backgroundColor = .clear
        accessibilityIdentifier = "marco.wallet.floating_card_overlay"

        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        backgroundView.backgroundColor = MarcoColors.canvasBackground
        addSubview(backgroundView)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.clipsToBounds = false
        scrollView.keyboardDismissMode = .interactive
        addSubview(scrollView)

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleDetailKeyboardFrame(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleDetailKeyboardHide(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)

        let tapBlank = UITapGestureRecognizer(target: self, action: #selector(handleBlankBackgroundTap(_:)))
        tapBlank.cancelsTouchesInView = false
        tapBlank.delegate = self
        addGestureRecognizer(tapBlank)

        // Circular floating '<' back button matching reference video top-left
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.accessibilityIdentifier = "marco.wallet.detail.back_button"
        backButton.accessibilityLabel = "返回卡包"
        backButton.setImage(
            MarcoSymbols.image("chevron.left", pointSize: 15, weight: .bold, hierarchicalColor: MarcoColors.primaryText),
            for: .normal
        )
        backButton.backgroundColor = MarcoColors.cardSurface
        backButton.applyContinuousCorners(19)
        backButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        backButton.layer.shadowColor = UIColor.black.cgColor
        backButton.layer.shadowOpacity = 0.08
        backButton.layer.shadowRadius = 8
        backButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        backButton.addTarget(self, action: #selector(handleBackTapped), for: .touchUpInside)
        addSubview(backButton)

        // Shared-element Hero Card docked cleanly at top of the scroll canvas
        heroCardView.translatesAutoresizingMaskIntoConstraints = false
        heroCardView.isUserInteractionEnabled = true
        configureHeroCard(with: spec)
        scrollView.addSubview(heroCardView)
        accessibilityViewIsModal = true

        dismissPanGesture.addTarget(self, action: #selector(handleHeroPan(_:)))
        dismissPanGesture.delegate = self
        heroCardView.addGestureRecognizer(dismissPanGesture)
        scrollView.panGestureRecognizer.require(toFail: dismissPanGesture)
        scrollView.delaysContentTouches = false
        scrollView.isScrollEnabled = false
        dismissPanGesture.isEnabled = false

        // Apple-style Detail Body directly underneath the docked card
        detailContentContainer.translatesAutoresizingMaskIntoConstraints = false
        detailContentContainer.backgroundColor = .clear
        scrollView.insertSubview(detailContentContainer, belowSubview: heroCardView)

        detailStack.translatesAutoresizingMaskIntoConstraints = false
        detailStack.axis = .vertical
        detailStack.spacing = 14
        detailStack.alignment = .fill
        detailContentContainer.addSubview(detailStack)

        // Identity Title & Subtitle block (like "Felix Young / Surf instructor · Low Tide")
        let resolvedTitle = (spec.detailTitle?.isEmpty == false) ? spec.detailTitle! : spec.title
        let resolvedSub = (spec.detailSubtitle?.isEmpty == false) ? spec.detailSubtitle! : spec.subtitle
        let identityBlock = UIStackView()
        identityBlock.axis = .vertical
        identityBlock.spacing = 3
        identityBlock.alignment = .leading

        identityTitleLabel.text = resolvedTitle
        identityTitleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        identityTitleLabel.textColor = MarcoColors.primaryText
        identityTitleLabel.numberOfLines = 2

        identitySubtitleLabel.text = resolvedSub
        identitySubtitleLabel.font = UIFont.systemFont(ofSize: 13.5, weight: .regular)
        identitySubtitleLabel.textColor = MarcoColors.secondaryText
        identitySubtitleLabel.numberOfLines = 2
        identitySubtitleLabel.isHidden = resolvedSub.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        identityBlock.addArrangedSubview(identityTitleLabel)
        identityBlock.addArrangedSubview(identitySubtitleLabel)
        detailStack.addArrangedSubview(identityBlock)

        if !spec.quickActions.isEmpty {
            let row = MarcoWalletQuickActionTilesRow(actions: spec.quickActions)
            detailStack.addArrangedSubview(row)
        }

        let guide = safeAreaLayoutGuide
        let hWidth = heroCardView.widthAnchor.constraint(equalTo: guide.widthAnchor, multiplier: 0.90)
        hWidth.priority = UILayoutPriority(999)
        let hHeight = heroCardView.heightAnchor.constraint(
            equalTo: heroCardView.widthAnchor, multiplier: 1 / CGFloat(MarcoPhysicalDeckPhysics.aspectRatio)
        )
        let hTop = heroCardView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 58)
        let hCenter = heroCardView.centerXAnchor.constraint(equalTo: scrollView.contentLayoutGuide.centerXAnchor)
        let dTop = detailContentContainer.topAnchor.constraint(equalTo: heroCardView.bottomAnchor, constant: 18)

        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: topAnchor),
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: guide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            backButton.topAnchor.constraint(equalTo: guide.topAnchor, constant: 10),
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            backButton.widthAnchor.constraint(equalToConstant: 38),
            backButton.heightAnchor.constraint(equalToConstant: 38),

            hWidth,
            heroCardView.widthAnchor.constraint(lessThanOrEqualToConstant: 544),
            hHeight,
            hTop,
            hCenter,

            dTop,
            detailContentContainer.widthAnchor.constraint(equalTo: heroCardView.widthAnchor),
            detailContentContainer.centerXAnchor.constraint(equalTo: scrollView.contentLayoutGuide.centerXAnchor),
            detailContentContainer.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -40),

            detailStack.topAnchor.constraint(equalTo: detailContentContainer.topAnchor),
            detailStack.leadingAnchor.constraint(equalTo: detailContentContainer.leadingAnchor),
            detailStack.trailingAnchor.constraint(equalTo: detailContentContainer.trailingAnchor),
            detailStack.bottomAnchor.constraint(equalTo: detailContentContainer.bottomAnchor),
        ])
    }

    func installBody(_ body: UIView) {
        body.translatesAutoresizingMaskIntoConstraints = false
        detailStack.addArrangedSubview(body)
        layoutIfNeeded()
    }

    private func configureHeroCard(with spec: MarcoWalletCardSpec) {
        heroCardView.configure(with: spec) { [weak self] in
            self?.onDismissRequested()
        }
        heroCardView.accessibilityIdentifier = nil
        heroCardView.setArrowHidden(true)
    }

    func updateHeader(with spec: MarcoWalletCardSpec) {
        configureHeroCard(with: spec)
        let resolvedTitle = (spec.detailTitle?.isEmpty == false) ? spec.detailTitle! : spec.title
        let resolvedSub = (spec.detailSubtitle?.isEmpty == false) ? spec.detailSubtitle! : spec.subtitle
        identityTitleLabel.text = resolvedTitle
        identitySubtitleLabel.text = resolvedSub
        identitySubtitleLabel.isHidden = resolvedSub.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func refreshDetailContentLayout(animated: Bool) {
        let update = {
            self.detailContentContainer.setNeedsLayout()
            self.scrollView.layoutIfNeeded()
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: update)
        } else {
            update()
        }
    }

    // MARK: - Shared-Element Morph Lifecycle

    func finishEntrance() {
        scrollView.isScrollEnabled = true
        scrollView.clipsToBounds = true
        dismissPanGesture.isEnabled = !UIAccessibility.isReduceMotionEnabled
    }

    func snapToPresentedState() {
        finishEntrance()
        alpha = 1.0
        backgroundView.alpha = 1.0
        heroCardView.alpha = 1.0
        backButton.alpha = 1.0
        backButton.transform = .identity
        detailContentContainer.alpha = 1.0
        detailContentContainer.transform = .identity
        heroCardView.layer.transform = CATransform3DIdentity
    }

    func prepareForPresentAnimation(startCenter: CGPoint, startSize: CGSize, startTransform3D: CATransform3D) {
        layoutIfNeeded()
        alpha = 1.0
        backgroundView.alpha = 0.0
        heroCardView.alpha = 1.0
        backButton.alpha = 0.0
        backButton.transform = CGAffineTransform(scaleX: 0.76, y: 0.76)
        detailContentContainer.alpha = 0.0
        detailContentContainer.transform = CGAffineTransform(translationX: 0, y: 32)

        morphHeroCard(toCenter: startCenter, size: startSize, transform3D: startTransform3D)
    }

    func animateBackdropIn() {
        backgroundView.alpha = 1.0
    }

    func animateBackdropOut() {
        backgroundView.alpha = 0.0
    }

    func fadeHeroForDeckSettle() {
        heroCardView.alpha = 0.0
    }

    func animateHeroCardToDockedState() {
        heroCardView.layer.transform = CATransform3DIdentity
    }

    func animateDetailChromeIn() {
        backButton.alpha = 1.0
        backButton.transform = .identity
        detailContentContainer.alpha = 1.0
        detailContentContainer.transform = .identity
    }

    func prepareForDismissAnimation() {
        endEditing(true)
        dismissPanGesture.isEnabled = false
        scrollView.isScrollEnabled = false
        scrollView.clipsToBounds = false
        // A detail page may have scrolled the header several screens away.
        // Bring it to just above the viewport while it is still fully hidden.
        let bottom = heroCardView.convert(heroCardView.bounds, to: self).maxY
        if bottom < -8 {
            heroCardView.layer.transform = CATransform3DMakeTranslation(0, -bottom - 8, 0)
        }
    }

    func animateDetailChromeOut() {
        backButton.alpha = 0.0
        backButton.transform = CGAffineTransform(scaleX: 0.78, y: 0.78)
        detailContentContainer.alpha = 0.0
        detailContentContainer.transform = CGAffineTransform(translationX: 0, y: 28)
    }

    func morphHeroCard(toCenter targetCenterInSelf: CGPoint, size targetSize: CGSize, transform3D: CATransform3D) {
        let dockedCenterInSelf = scrollView.convert(heroCardView.center, to: self)
        let dx = targetCenterInSelf.x - dockedCenterInSelf.x
        let dy = targetCenterInSelf.y - dockedCenterInSelf.y
        let sx = max(0.5, targetSize.width / max(1.0, heroCardView.bounds.width))
        let sy = max(0.5, targetSize.height / max(1.0, heroCardView.bounds.height))

        var t = CATransform3DMakeTranslation(dx, dy, 0)
        t = CATransform3DConcat(transform3D, t)
        if abs(sx - 1.0) > 0.01 || abs(sy - 1.0) > 0.01 {
            t = CATransform3DScale(t, sx, sy, 1.0)
        }
        heroCardView.layer.transform = t
    }

    // MARK: - Interactive Dismiss Gestures

    @objc private func handleBackTapped() {
        MarcoHaptics.selection()
        onDismissRequested()
    }

    @objc private func handleBlankBackgroundTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        MarcoHaptics.selection()
        onDismissRequested()
    }

    @objc private func handleHeroPan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        let velocity = recognizer.velocity(in: self)
        switch recognizer.state {
        case .changed:
            let dy = max(-18, translation.y)
            let progress = max(0, min(1, dy / 180))
            let scale = 1.0 - progress * 0.05
            heroCardView.layer.transform = CATransform3DScale(
                CATransform3DMakeTranslation(0, dy * 0.85, 0),
                scale,
                scale,
                1.0
            )
            backgroundView.alpha = 1.0 - progress * 0.50
            detailContentContainer.alpha = 1.0 - progress * 0.85
            detailContentContainer.transform = CGAffineTransform(translationX: 0, y: dy * 0.35)
            backButton.alpha = 1.0 - progress
        case .ended, .cancelled:
            if recognizer.state == .ended && (translation.y > 68 || velocity.y > 480) {
                MarcoHaptics.selection()
                onDismissRequested()
            } else {
                UIView.animate(
                    withDuration: 0.36,
                    delay: 0,
                    usingSpringWithDamping: 0.82,
                    initialSpringVelocity: 0.5,
                    options: [.allowUserInteraction]
                ) {
                    self.heroCardView.layer.transform = CATransform3DIdentity
                    self.backgroundView.alpha = 1.0
                    self.detailContentContainer.alpha = 1.0
                    self.detailContentContainer.transform = .identity
                    self.backButton.alpha = 1.0
                }
            }
        default:
            break
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === dismissPanGesture {
            if UIAccessibility.isReduceMotionEnabled { return false }
            let v = dismissPanGesture.velocity(in: self)
            return v.y > abs(v.x) * 1.15 && scrollView.contentOffset.y <= 4
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer is UITapGestureRecognizer else { return true }
        return isBlankSpace(touch.view)
    }

    func isBlankSpace(_ hit: UIView?) -> Bool {
        // Empty margins and transparent stack gaps dismiss. Touches inside
        // buttons (including their image views), text editors or panels do not.
        var node = hit
        while let view = node {
            if view === self || view === scrollView || view === backgroundView { return true }
            if view is UIControl || view is UITextView || view is UIScrollView || view is UILabel { return false }
            if (view.backgroundColor?.cgColor.alpha ?? 0) > 0.01 { return false }
            if view.gestureRecognizers?.contains(where: { $0 is UITapGestureRecognizer }) == true { return false }
            node = view.superview
        }
        return false
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleDetailKeyboardFrame(_ note: Notification) {
        guard let endFrame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let localFrame = convert(endFrame, from: nil)
        let overlap = max(0, bounds.maxY - localFrame.minY - safeAreaInsets.bottom)
        let bottomInset = max(24, overlap + 18)
        scrollView.contentInset.bottom = bottomInset
        scrollView.verticalScrollIndicatorInsets.bottom = bottomInset
    }

    @objc private func handleDetailKeyboardHide(_ note: Notification) {
        scrollView.contentInset.bottom = 0
        scrollView.verticalScrollIndicatorInsets.bottom = 0
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            backButton.applyHairlineBorder(color: MarcoColors.hairlineBorder)
        }
    }
}
