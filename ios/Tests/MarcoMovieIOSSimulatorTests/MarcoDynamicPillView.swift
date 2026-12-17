// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Interactive design study. Hosted only in the simulator test target.
#if os(iOS)
import UIKit

final class MarcoDynamicPillView: UIView {
    enum Card: Int, CaseIterable {
        case brand, resume, source, cloud, favorites

        var next: Card { Card.allCases[(rawValue + 1) % Card.allCases.count] }
    }

    struct Content {
        let title: String
        let subtitle: String
        let badge: String
        var progress: Float? = nil
        var poster: UIImage? = nil
    }

    var onCard: ((Card) -> Void)?
    var onSearch: (() -> Void)?
    var onSettings: (() -> Void)?
    private(set) var front: Card = .brand
    private let tray = UIVisualEffectView()
    private let deck = UIButton(type: .custom)
    private let search = UIButton(type: .system)
    private let settings = UIButton(type: .system)
    private let cards = Card.allCases.map { CardFace(card: $0) }
    private var animating = false
    private var pendingResume = false
    private var hasHistory = false

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 68) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        // Only the backing material clips. Cards can travel outside its bounds during a swipe.
        tray.clipsToBounds = true
        addSubview(tray)
        for (button, symbol, name) in [(search, "magnifyingglass", "搜索"), (settings, "gearshape", "设置")] {
            button.setImage(UIImage(systemName: symbol, withConfiguration:
                UIImage.SymbolConfiguration(pointSize: 19, weight: .semibold)), for: .normal)
            button.tintColor = .label
            button.accessibilityLabel = name
            // Plain symbols share the tray’s material. Only the hit areas are 44 pt wide.
            tray.contentView.addSubview(button)
        }
        search.addAction(UIAction { [weak self] _ in self?.onSearch?() }, for: .touchUpInside)
        settings.addAction(UIAction { [weak self] _ in self?.onSettings?() }, for: .touchUpInside)
        addSubview(deck)
        cards.forEach { deck.addSubview($0) }
        deck.addAction(UIAction { [weak self] _ in
            guard let self = self, !self.animating else { return }
            self.onCard?(self.front)
        }, for: .touchUpInside)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
        pan.maximumNumberOfTouches = 1
        deck.addGestureRecognizer(pan)
        deck.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "下一张卡片") { [weak self] _ in
                guard let self = self, !self.animating else { return false }
                self.advance(direction: CGPoint(x: 0, y: -1))
                return true
            }
        ]
        accessibilityElements = [deck, search, settings]
        NotificationCenter.default.addObserver(self, selector: #selector(refreshMaterial),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
        refreshMaterial()
        update(.brand, Content(title: "Marco Movie", subtitle: "点击回到首页顶部", badge: ""))
        update(.resume, Content(title: "继续观看", subtitle: "暂无观看记录", badge: ""))
        update(.source, Content(title: "切换片源", subtitle: "选择或导入片源", badge: "换源"))
        update(.cloud, Content(title: "云盘中心", subtitle: "管理网盘与同步", badge: ""))
        update(.favorites, Content(title: "追剧收藏", subtitle: "查看收藏", badge: ""))
        arrange()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    @objc private func refreshMaterial() {
        tray.backgroundColor = .clear
        if UIAccessibility.isReduceTransparencyEnabled {
            tray.effect = nil
            tray.backgroundColor = .secondarySystemBackground
            return
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            tray.effect = UIGlassEffect(style: .regular)
            tray.cornerConfiguration = .capsule()
            return
        }
        #endif
        tray.effect = UIBlurEffect(style: .systemMaterial)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        tray.frame = bounds
        if tray.effect == nil || tray.effect is UIBlurEffect { tray.layer.cornerRadius = bounds.height / 2 }
        settings.frame = CGRect(x: bounds.width - 54, y: bounds.midY - 22, width: 44, height: 44)
        search.frame = settings.frame.offsetBy(dx: -50, dy: 0)
        deck.frame = CGRect(x: 10, y: 0, width: max(0, search.frame.minX - 22), height: bounds.height)
        for view in cards {
            view.bounds = CGRect(x: 0, y: 0, width: deck.bounds.width, height: 51)
            view.center = CGPoint(x: deck.bounds.midX, y: deck.bounds.midY - 3.5)
        }
    }

    func update(_ card: Card, _ content: Content) {
        if card == .resume { hasHistory = content.progress != nil }
        cards[card.rawValue].configure(content)
        if front == card { deck.accessibilityLabel = cards[card.rawValue].accessibilityLabel }
    }

    func playbackReturned() {
        guard hasHistory else { return }
        if animating { pendingResume = true; return }
        front = .resume
        arrange()
    }

    private func arrange(excluding outgoing: Card? = nil) {
        for card in Card.allCases where card != outgoing {
            let view = cards[card.rawValue]
            let depth = (card.rawValue - front.rawValue + cards.count) % cards.count
            view.layer.zPosition = CGFloat(cards.count - depth)
            view.alpha = depth < 3 ? 1 : 0
            let scale = 1 - CGFloat(min(depth, 2)) * 0.06
            view.transform = CGAffineTransform(translationX: 0, y: CGFloat(min(depth, 2)) * 5.5)
                .scaledBy(x: scale, y: scale)
        }
        deck.accessibilityLabel = cards[front.rawValue].accessibilityLabel
        deck.accessibilityValue = "\(front.rawValue + 1) / \(cards.count)"
    }

    static func commits(_ delta: CGPoint, velocity: CGPoint, width: CGFloat) -> Bool {
        let distance = hypot(delta.x, delta.y)
        guard distance > 1 else { return false }
        let unit = CGPoint(x: delta.x / distance, y: delta.y / distance)
        let speed = unit.x * velocity.x + unit.y * velocity.y
        let span = hypot(unit.x * width * 0.44, unit.y * 51 * 0.90)
        return distance >= span * (speed >= 260 ? 0.12 : 0.25)
    }

    @objc private func drag(_ pan: UIPanGestureRecognizer) {
        guard !animating else { return }
        let d = pan.translation(in: self)
        let view = cards[front.rawValue]
        switch pan.state {
        case .changed:
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            let factor = min(0.85, 115 / max(1, hypot(d.x, d.y)))
            view.transform = CGAffineTransform(translationX: d.x * factor, y: d.y * factor)
                .rotated(by: min(0.17, max(-0.17, d.x / 730)))
        case .ended where Self.commits(d, velocity: pan.velocity(in: self), width: deck.bounds.width):
            advance(direction: d)
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.18,
                           delay: 0, options: [.allowUserInteraction, .beginFromCurrentState],
                           animations: { view.transform = .identity })
        default: break
        }
    }

    private func advance(direction: CGPoint) {
        let outgoing = front
        let view = cards[outgoing.rawValue]
        if UIAccessibility.isReduceMotionEnabled {
            front = outgoing.next
            arrange()
            return
        }
        let length = max(1, hypot(direction.x, direction.y))
        let x = direction.x / length, y = direction.y / length
        animating = true
        UIView.animate(withDuration: 0.155, delay: 0, options: [.beginFromCurrentState, .curveEaseOut], animations: {
            view.transform = CGAffineTransform(translationX: x * self.deck.bounds.width * 0.59, y: y * 72)
                .rotated(by: x * 0.16).scaledBy(x: 0.9, y: 0.9)
        }, completion: { _ in
            self.front = outgoing.next
            view.layer.zPosition = 0
            UIView.animate(withDuration: 0.195, animations: {
                self.arrange(excluding: outgoing)
                view.transform = CGAffineTransform(translationX: 0, y: 11).scaledBy(x: 0.88, y: 0.88)
                view.alpha = 0
            }, completion: { _ in
                self.animating = false
                if self.pendingResume && self.hasHistory { self.front = .resume }
                self.pendingResume = false
                self.arrange()
                UIAccessibility.post(notification: .announcement, argument: self.deck.accessibilityLabel)
            })
        })
    }
}

private final class CardFace: UIView {
    private let card: MarcoDynamicPillView.Card
    private let icon = UIImageView()
    private let title = UILabel()
    private let subtitle = UILabel()
    private let badge = UILabel()
    private let progress = UIProgressView(progressViewStyle: .default)
    private let gradient = CAGradientLayer()
    private let accent: UIColor

    init(card: MarcoDynamicPillView.Card) {
        self.card = card
        accent = [UIColor.systemIndigo, .systemPink, .systemBlue, .systemTeal, .systemOrange][card.rawValue]
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = 25.5
        clipsToBounds = true
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(gradient)
        [icon, title, subtitle, badge, progress].forEach { addSubview($0) }
        icon.contentMode = .scaleAspectFit
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        subtitle.font = .systemFont(ofSize: 10.5)
        subtitle.textColor = .secondaryLabel
        badge.font = .systemFont(ofSize: 10, weight: .bold)
        badge.textAlignment = .center
        badge.layer.cornerRadius = 10
        badge.clipsToBounds = true
        progress.progressTintColor = accent
        updatePalette()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updatePalette()
    }

    private func updatePalette() {
        let dark = traitCollection.userInterfaceStyle == .dark
        let tint = accent.resolvedColor(with: traitCollection)
        let base = dark ? UIColor(white: 0.08, alpha: 1) : .white
        backgroundColor = base
        gradient.colors = [tint.withAlphaComponent(dark ? 0.38 : 0.05).cgColor,
                           tint.withAlphaComponent(dark ? 0.09 : 0.20).cgColor]
        badge.backgroundColor = tint.withAlphaComponent(0.16)
        icon.tintColor = dark ? .white : .label
        if card == .brand {
            icon.image = UIImage(named: dark ? "BrandHorizontalDark" : "BrandHorizontalLight")
        }
    }

    func configure(_ content: MarcoDynamicPillView.Content) {
        accessibilityLabel = [content.title, content.subtitle, content.badge].filter { !$0.isEmpty }.joined(separator: "，")
        title.text = content.title
        subtitle.text = content.subtitle
        badge.text = content.badge
        progress.isHidden = content.progress == nil
        progress.progress = min(1, max(0, content.progress ?? 0))
        if card != .brand {
            let symbols = ["", "play.circle.fill", "globe", "cloud.fill", "heart.fill"]
            icon.image = content.poster ?? UIImage(systemName: symbols[card.rawValue])
            icon.contentMode = content.poster == nil ? .scaleAspectFit : .scaleAspectFill
            icon.clipsToBounds = true
            icon.layer.cornerRadius = content.poster == nil ? 0 : 7
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
        if card == .brand {
            icon.frame = CGRect(x: 10, y: 5, width: bounds.width - 20, height: 26)
            subtitle.textAlignment = .center
            subtitle.frame = CGRect(x: 4, y: 30, width: bounds.width - 8, height: 15)
            return
        }
        icon.frame = CGRect(x: 12, y: 10, width: 28, height: 31)
        let badgeWidth = bounds.width >= 180 && badge.text?.isEmpty == false
            ? min(55, badge.intrinsicContentSize.width + 13) : 0
        badge.frame = CGRect(x: bounds.width - badgeWidth - 12, y: 15, width: badgeWidth, height: 21)
        let width = max(0, badge.frame.minX - 54)
        title.frame = CGRect(x: 48, y: 6, width: width, height: 18)
        subtitle.frame = CGRect(x: 48, y: 24, width: width, height: 15)
        progress.frame = CGRect(x: 48, y: 41, width: width, height: 2)
    }
}
#endif
