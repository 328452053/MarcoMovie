// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — V4 Vertical 3D Ribbon-Helix Studio Gallery Stage
// (Continuous-Corner 3D Poster Slabs + Center-Card Invariant + Real-Time Pinch Curvature/Spacing/Scale + 120Hz Inertia + Live Radial Glow)

import MarcoIOSCore
import UIKit

// MARK: - Weak CADisplayLink Proxy (Zero Retain Cycle)

private final class HelixDisplayLinkProxy: NSObject {
    weak var owner: StudioRibbonHelixViewController?

    init(owner: StudioRibbonHelixViewController) {
        self.owner = owner
    }

    @objc func step(_ link: CADisplayLink) {
        owner?.handleDisplayLinkTick(link)
    }
}

// MARK: - Passthrough Chrome Container (Never Steals 3D Stage or Poker Deck Touches)

private final class HelixPassthroughView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

// MARK: - Top-Right 3D Circular Poker Deck Studio Switcher

/// Sleek native 3D circular poker deck switcher positioned in the top-right safe area:
/// - Renders one miniature 3D poker card per studio tab arranged in a circular fan/arc ring (`m34 = -1 / 480`)
/// - Single-finger tap brings a card to front (or cycles to next when tapping the front card)
/// - Single-finger pan/flick rotates the circular fan smoothly and snaps magnetically
/// - Two-finger pinch dynamically scales card size, ring radius, and fan angular spacing (`0.72...1.55`)
public final class CircularPokerDeckSwitcherView: UIView, UIGestureRecognizerDelegate {
    public struct StudioTab: Equatable {
        public let id: String
        public let shortTitle: String
        public let fullTitle: String
        public let accentColor: UIColor
        public let suitSymbolName: String

        public init(
            id: String,
            shortTitle: String,
            fullTitle: String,
            accentColor: UIColor,
            suitSymbolName: String
        ) {
            self.id = id
            self.shortTitle = shortTitle
            self.fullTitle = fullTitle
            self.accentColor = accentColor
            self.suitSymbolName = suitSymbolName
        }
    }

    private final class PokerMiniCardView: UIView {
        let tab: StudioTab

        private let surfaceLayer = CAGradientLayer()
        private let innerFrameLayer = CALayer()
        private let topSuitView = UIImageView()
        private let bottomSuitView = UIImageView()
        private let titleLabel = UILabel()

        init(tab: StudioTab) {
            self.tab = tab
            super.init(frame: CGRect(x: 0, y: 0, width: 48, height: 66))
            setup()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        private func setup() {
            backgroundColor = .clear
            isUserInteractionEnabled = false
            layer.cornerCurve = .continuous
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOffset = CGSize(width: 0, height: 5)
            layer.shadowRadius = 10
            layer.shadowOpacity = 0.55

            surfaceLayer.type = .axial
            surfaceLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
            surfaceLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
            surfaceLayer.cornerCurve = .continuous
            surfaceLayer.masksToBounds = true
            surfaceLayer.allowsEdgeAntialiasing = true
            layer.addSublayer(surfaceLayer)

            innerFrameLayer.cornerCurve = .continuous
            innerFrameLayer.borderWidth = 0.75
            innerFrameLayer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
            surfaceLayer.addSublayer(innerFrameLayer)

            let suitImage = MarcoSymbols.image(tab.suitSymbolName, pointSize: 10, weight: .bold)?
                .withRenderingMode(.alwaysTemplate)

            topSuitView.image = suitImage
            topSuitView.tintColor = UIColor.white.withAlphaComponent(0.95)
            topSuitView.contentMode = .scaleAspectFit
            addSubview(topSuitView)

            bottomSuitView.image = suitImage
            bottomSuitView.tintColor = UIColor.white.withAlphaComponent(0.55)
            bottomSuitView.contentMode = .scaleAspectFit
            bottomSuitView.transform = CGAffineTransform(rotationAngle: .pi)
            addSubview(bottomSuitView)

            titleLabel.text = tab.shortTitle
            titleLabel.textColor = .white
            titleLabel.textAlignment = .center
            titleLabel.numberOfLines = 1
            titleLabel.adjustsFontSizeToFitWidth = true
            titleLabel.minimumScaleFactor = 0.65
            titleLabel.layer.shadowColor = UIColor.black.cgColor
            titleLabel.layer.shadowOpacity = 0.65
            titleLabel.layer.shadowOffset = CGSize(width: 0, height: 1)
            titleLabel.layer.shadowRadius = 3
            addSubview(titleLabel)

            applyVisualStyle(deckScale: 1.0, focusWeight: 0.0)
        }

        func applyVisualStyle(deckScale: CGFloat, focusWeight: CGFloat) {
            let s = min(max(deckScale, 0.72), 1.55)
            let clampedFocus = min(max(focusWeight, 0.0), 1.0)
            let w = bounds.width
            let h = bounds.height
            let cornerR: CGFloat = 9.0 * s

            var hue: CGFloat = 0.6
            var sat: CGFloat = 0.7
            var bri: CGFloat = 0.6
            var alp: CGFloat = 1.0
            let topColor: UIColor
            let midColor: UIColor
            let bottomColor: UIColor
            if tab.accentColor.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &alp) {
                let topB: CGFloat = 0.24 + clampedFocus * 0.26
                let midB: CGFloat = 0.14 + clampedFocus * 0.16
                let botB: CGFloat = 0.08 + clampedFocus * 0.08
                let clampedSat: CGFloat = min(max(sat * (0.72 + clampedFocus * 0.26), 0.32), 0.92)
                topColor = UIColor(hue: hue, saturation: clampedSat, brightness: topB, alpha: 1.0)
                midColor = UIColor(hue: hue, saturation: clampedSat * 0.92, brightness: midB, alpha: 1.0)
                bottomColor = UIColor(hue: hue, saturation: clampedSat * 0.85, brightness: botB, alpha: 1.0)
            } else {
                topColor = UIColor(red: 0.22, green: 0.24, blue: 0.34, alpha: 1.0)
                midColor = UIColor(red: 0.12, green: 0.14, blue: 0.20, alpha: 1.0)
                bottomColor = UIColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 1.0)
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)

            layer.cornerRadius = cornerR
            surfaceLayer.frame = bounds
            surfaceLayer.cornerRadius = cornerR
            surfaceLayer.colors = [topColor.cgColor, midColor.cgColor, bottomColor.cgColor]

            let borderW: CGFloat = clampedFocus > 0.6 ? 1.25 : 0.75
            let borderAlpha: CGFloat = 0.24 + clampedFocus * 0.56
            surfaceLayer.borderWidth = borderW
            surfaceLayer.borderColor = (clampedFocus > 0.6
                ? UIColor(red: 1.0, green: 0.93, blue: 0.78, alpha: borderAlpha)
                : UIColor.white.withAlphaComponent(borderAlpha)
            ).cgColor

            let inset: CGFloat = max(3.0 * s, 2.5)
            innerFrameLayer.frame = bounds.insetBy(dx: inset, dy: inset)
            innerFrameLayer.cornerRadius = max(cornerR - inset * 0.6, 4.0)
            innerFrameLayer.borderColor = UIColor.white.withAlphaComponent(0.10 + clampedFocus * 0.16).cgColor

            if clampedFocus > 0.65 {
                layer.shadowColor = tab.accentColor.cgColor
                layer.shadowOpacity = Float(0.45 + clampedFocus * 0.32)
                layer.shadowRadius = 12.0 * s
                layer.shadowOffset = CGSize(width: 0, height: 4.0 * s)
            } else {
                layer.shadowColor = UIColor.black.cgColor
                layer.shadowOpacity = 0.50
                layer.shadowRadius = 8.0 * s
                layer.shadowOffset = CGSize(width: 0, height: 4.0 * s)
            }

            CATransaction.commit()

            let pipSize: CGFloat = max(9.0 * s, 7.5)
            let pipPad: CGFloat = max(5.0 * s, 4.0)
            topSuitView.frame = CGRect(x: pipPad, y: pipPad, width: pipSize, height: pipSize)
            bottomSuitView.frame = CGRect(
                x: w - pipPad - pipSize,
                y: h - pipPad - pipSize,
                width: pipSize,
                height: pipSize
            )

            let fontSize: CGFloat = min(max(11.5 * s, 9.0), 18.0)
            titleLabel.font = UIFont.systemFont(ofSize: fontSize, weight: clampedFocus > 0.6 ? .heavy : .bold)
            titleLabel.alpha = 0.76 + clampedFocus * 0.24
            let labelPad: CGFloat = 4.0 * s
            let labelH: CGFloat = max(16.0 * s, 14.0)
            titleLabel.frame = CGRect(
                x: labelPad,
                y: (h - labelH) * 0.5 + 1.0,
                width: max(w - labelPad * 2.0, 12.0),
                height: labelH
            )
        }
    }

    public static let minDeckScale: CGFloat = 0.72
    public static let maxDeckScale: CGFloat = 1.55
    private static let perspectiveDistance: CGFloat = 480.0

    public private(set) var tabs: [StudioTab] = []
    public private(set) var selectedIndex: Int = 0
    public private(set) var deckScale: CGFloat = 1.0

    public var onSelectStudio: ((String) -> Void)?
    public var onPreferredSizeChanged: ((CGSize) -> Void)?

    private let stageView = UIView()
    private var cardViews: [PokerMiniCardView] = []
    private var projectedCenters: [CGPoint] = []
    private var projectedSizes: [CGSize] = []

    private var ringOffset: CGFloat = 0.0
    private var pinchStartScale: CGFloat = 1.0
    private var lastDetentBucket: Int = 1 // 0 = min, 1 = mid, 2 = default(1.0), 3 = max

    private var tapGesture: UITapGestureRecognizer!
    private var panGesture: UIPanGestureRecognizer!
    private var pinchGesture: UIPinchGestureRecognizer!

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        isAccessibilityElement = false
        accessibilityIdentifier = "marco.studio_helix.poker_deck"

        stageView.translatesAutoresizingMaskIntoConstraints = false
        stageView.backgroundColor = .clear
        stageView.clipsToBounds = false
        addSubview(stageView)

        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / Self.perspectiveDistance
        stageView.layer.sublayerTransform = perspective

        NSLayoutConstraint.activate([
            stageView.topAnchor.constraint(equalTo: topAnchor),
            stageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stageView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tapGesture.delegate = self
        addGestureRecognizer(tapGesture)

        panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        panGesture.maximumNumberOfTouches = 1
        panGesture.delegate = self
        addGestureRecognizer(panGesture)

        pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinchGesture.delegate = self
        addGestureRecognizer(pinchGesture)
    }

    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Generous hit apron makes two-finger pinching comfortable even at compact scale
        let expanded = bounds.insetBy(dx: -10, dy: -10)
        return expanded.contains(point)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / Self.perspectiveDistance
        stageView.layer.sublayerTransform = perspective
        layoutCards(animated: false)
    }

    public func preferredContainerSize(forScale scale: CGFloat) -> CGSize {
        let s = min(max(scale, Self.minDeckScale), Self.maxDeckScale)
        let w = round(144.0 * s)
        let h = round(92.0 * s)
        return CGSize(width: w, height: h)
    }

    public func configure(tabs: [StudioTab], selectedId: String) {
        self.tabs = tabs
        for view in cardViews {
            view.removeFromSuperview()
        }
        cardViews.removeAll()
        projectedCenters = Array(repeating: .zero, count: tabs.count)
        projectedSizes = Array(repeating: .zero, count: tabs.count)

        for tab in tabs {
            let card = PokerMiniCardView(tab: tab)
            stageView.addSubview(card)
            cardViews.append(card)
        }

        let matched = tabs.firstIndex(where: { $0.id == selectedId }) ?? 0
        selectedIndex = matched
        ringOffset = CGFloat(matched)
        onPreferredSizeChanged?(preferredContainerSize(forScale: deckScale))
        layoutCards(animated: false)
    }

    public func selectStudio(id: String, animated: Bool) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        selectedIndex = idx
        ringOffset = CGFloat(idx)
        layoutCards(animated: animated)
    }

    public func applyPinchScale(_ scale: CGFloat, animated: Bool = false) {
        let clamped = min(max(scale, Self.minDeckScale), Self.maxDeckScale)
        deckScale = clamped
        onPreferredSizeChanged?(preferredContainerSize(forScale: clamped))
        layoutCards(animated: animated)
    }

    private func normalizedRingDelta(index: Int, offset: CGFloat, count: Int) -> CGFloat {
        let countF = CGFloat(max(count, 1))
        var rel = CGFloat(index) - offset
        let halfCount = countF * 0.5
        while rel > halfCount {
            rel -= countF
        }
        while rel < -halfCount {
            rel += countF
        }
        return rel
    }

    private func wrappedIndex(_ rawIndex: Int) -> Int {
        let count = tabs.count
        guard count > 0 else { return 0 }
        let mod = rawIndex % count
        return mod >= 0 ? mod : mod + count
    }

    private func layoutCards(animated: Bool) {
        let count = cardViews.count
        guard count > 0 else { return }

        let s = deckScale
        let cardW: CGFloat = round(48.0 * s)
        let cardH: CGFloat = round(66.0 * s)
        let ringRadiusX: CGFloat = 34.0 * s
        let ringRadiusY: CGFloat = 13.0 * s
        let scaleRangeFactor: CGFloat = (s - Self.minDeckScale) / (Self.maxDeckScale - Self.minDeckScale)
        let angularStep: CGFloat = 0.42 + 0.24 * scaleRangeFactor

        let stageW = max(bounds.width, preferredContainerSize(forScale: s).width)
        let stageH = max(bounds.height, preferredContainerSize(forScale: s).height)
        // Anchor circular fan center slightly right-of-center so cards fan cleanly inward without clipping trailing edge
        let pivotX: CGFloat = stageW * 0.54
        let pivotY: CGFloat = stageH * 0.50

        let applyBlock: () -> Void = { [weak self] in
            guard let self = self else { return }
            for (idx, card) in self.cardViews.enumerated() {
                let rel = self.normalizedRingDelta(index: idx, offset: self.ringOffset, count: count)
                let absRel = abs(rel)
                let theta = rel * angularStep
                let focusWeight: CGFloat = exp(-(rel * rel) / 0.26)

                let offsetX: CGFloat = sin(theta) * ringRadiusX
                let arcY: CGFloat = (1.0 - cos(theta)) * ringRadiusY
                let liftY: CGFloat = focusWeight * (3.0 * s)
                let offsetY: CGFloat = arcY - liftY
                let liftZ: CGFloat = focusWeight * (28.0 * s)
                let recedeZ: CGFloat = absRel * (13.0 * s)
                let posZ: CGFloat = liftZ - recedeZ
                let rotY: CGFloat = -sin(theta) * 0.42
                let rotX: CGFloat = absRel * 0.08
                let rotZ: CGFloat = theta * 0.62
                let cardScale: CGFloat = 0.85 + focusWeight * 0.21

                card.bounds = CGRect(x: 0, y: 0, width: cardW, height: cardH)
                card.center = CGPoint(x: pivotX, y: pivotY)
                card.applyVisualStyle(deckScale: s, focusWeight: focusWeight)

                var t = CATransform3DIdentity
                t = CATransform3DTranslate(t, offsetX, offsetY, posZ)
                t = CATransform3DRotate(t, rotY, 0, 1, 0)
                t = CATransform3DRotate(t, rotX, 1, 0, 0)
                t = CATransform3DRotate(t, rotZ, 0, 0, 1)
                t = CATransform3DScale(t, cardScale, cardScale, 1.0)
                card.layer.transform = t
                card.layer.zPosition = posZ + 60.0
                let rawAlpha: CGFloat = 0.72 + focusWeight * 0.28
                card.alpha = max(0.58, min(1.0, rawAlpha))

                let perspDenom: CGFloat = max(Self.perspectiveDistance - posZ, 120.0)
                let persp: CGFloat = Self.perspectiveDistance / perspDenom
                let projX: CGFloat = pivotX + offsetX * persp
                let projY: CGFloat = pivotY + offsetY * persp
                let projW: CGFloat = cardW * cardScale * persp
                let projH: CGFloat = cardH * cardScale * persp
                if idx < self.projectedCenters.count {
                    self.projectedCenters[idx] = CGPoint(x: projX, y: projY)
                    self.projectedSizes[idx] = CGSize(width: projW, height: projH)
                }
            }
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(
                withDuration: 0.42,
                delay: 0,
                usingSpringWithDamping: 0.76,
                initialSpringVelocity: 0.45,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: applyBlock
            )
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            applyBlock()
            CATransaction.commit()
        }
    }

    // MARK: - Poker Deck Gestures (Tap + Single-Finger Pan + Two-Finger Pinch)

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        false
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard !tabs.isEmpty else { return }
        let pt = gesture.location(in: stageView)

        var hitIndex: Int?
        var highestZ: CGFloat = -CGFloat.greatestFiniteMagnitude
        for idx in 0..<cardViews.count {
            let center = projectedCenters[idx]
            let size = projectedSizes[idx]
            let halfW = max(size.width * 0.56, 22.0)
            let halfH = max(size.height * 0.56, 28.0)
            if abs(pt.x - center.x) <= halfW && abs(pt.y - center.y) <= halfH {
                let z = cardViews[idx].layer.zPosition
                if z > highestZ {
                    highestZ = z
                    hitIndex = idx
                }
            }
        }

        let targetIdx: Int
        if let tapped = hitIndex, tapped != selectedIndex {
            targetIdx = tapped
        } else {
            targetIdx = wrappedIndex(selectedIndex + 1)
        }

        selectedIndex = targetIdx
        ringOffset = CGFloat(targetIdx)
        MarcoHaptics.selection()
        layoutCards(animated: true)
        onSelectStudio?(tabs[targetIdx].id)
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard tabs.count > 1 else { return }
        let dragUnit: CGFloat = max(42.0 * deckScale, 28.0)

        switch gesture.state {
        case .changed:
            let translation = gesture.translation(in: stageView)
            gesture.setTranslation(.zero, in: stageView)
            let combined = translation.x + translation.y * 0.25
            ringOffset -= combined / dragUnit
            let nearest = wrappedIndex(Int(round(ringOffset)))
            if nearest != selectedIndex {
                selectedIndex = nearest
                MarcoHaptics.selection()
            }
            layoutCards(animated: false)

        case .ended, .cancelled, .failed:
            let velocityX = gesture.velocity(in: stageView).x
            var targetRaw = Int(round(ringOffset))
            if velocityX < -260.0 {
                targetRaw += 1
            } else if velocityX > 260.0 {
                targetRaw -= 1
            }
            let snapped = wrappedIndex(targetRaw)
            let changed = snapped != selectedIndex
            selectedIndex = snapped
            ringOffset = CGFloat(snapped)
            if changed {
                MarcoHaptics.selection()
            }
            layoutCards(animated: true)
            onSelectStudio?(tabs[snapped].id)

        default:
            break
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            pinchStartScale = deckScale

        case .changed:
            let raw = pinchStartScale * gesture.scale
            let clamped = min(max(raw, Self.minDeckScale), Self.maxDeckScale)
            deckScale = clamped

            let nextBucket: Int
            if clamped <= Self.minDeckScale + 0.015 {
                nextBucket = 0
            } else if clamped >= Self.maxDeckScale - 0.015 {
                nextBucket = 3
            } else if abs(clamped - 1.0) <= 0.04 {
                nextBucket = 2
            } else {
                nextBucket = 1
            }
            if nextBucket != lastDetentBucket && (nextBucket == 0 || nextBucket == 2 || nextBucket == 3) {
                MarcoHaptics.light()
            }
            lastDetentBucket = nextBucket

            onPreferredSizeChanged?(preferredContainerSize(forScale: clamped))
            layoutCards(animated: false)

        case .ended, .cancelled, .failed:
            if abs(deckScale - 1.0) < 0.06 {
                deckScale = 1.0
                onPreferredSizeChanged?(preferredContainerSize(forScale: 1.0))
                layoutCards(animated: true)
            }

        default:
            break
        }
    }
}

// MARK: - Premium Native 3D Poster Card Slab (Continuous-Corner Backplate + Bevel + Specular Sheen)

/// Sculpted V4 3D movie poster slab engineered for artifact-free perspective rotations:
/// - Soft recessed `depthShadowLayer` (`z = -7.0`, continuous `16pt` radius)
/// - Matched continuous-corner metallic dark `backplateLayer` (`z = -2.5`, continuous `16pt` radius)
/// - High-res `frontFaceLayer` (`z = 0`, continuous `16pt` radius, `1px` specular bevel highlight border)
/// - Angle-reactive `specularSheenLayer` sweeping across the poster face with live 3D yaw, pitch & focus
/// - Dynamic `titleZoneScrimLayer` darkening cards as they slide behind the bottom focus title zone
private final class StudioPosterSlab3DLayer: CATransformLayer {
    static let cornerRadiusValue: CGFloat = 16.0

    let depthShadowLayer = CALayer()
    let backplateLayer = CAGradientLayer()
    let frontFaceLayer = CALayer()
    let posterContentLayer = CALayer()
    let bevelSheenLayer = CAGradientLayer()
    let specularSheenLayer = CAGradientLayer()
    let titleZoneScrimLayer = CALayer()

    private var slabSize: CGSize = CGSize(width: 176, height: 260)

    override init() {
        super.init()
        setupSublayers()
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSublayers()
    }

    private func setupSublayers() {
        let scale = max(UIScreen.main.scale, 1.0)
        let onePixel = 1.0 / scale

        // 1. Soft recessed volumetric depth shadow plane (z = -7.0)
        depthShadowLayer.backgroundColor = UIColor.black.withAlphaComponent(0.32).cgColor
        depthShadowLayer.cornerRadius = Self.cornerRadiusValue
        depthShadowLayer.cornerCurve = .continuous
        depthShadowLayer.shadowColor = UIColor.black.cgColor
        depthShadowLayer.shadowOpacity = 0.58
        depthShadowLayer.shadowRadius = 22.0
        depthShadowLayer.shadowOffset = CGSize(width: 0, height: 14)
        depthShadowLayer.zPosition = -7.0

        // 2. Matched continuous-corner metallic tinted dark backplate (z = -2.5)
        backplateLayer.type = .axial
        backplateLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        backplateLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        backplateLayer.cornerRadius = Self.cornerRadiusValue
        backplateLayer.cornerCurve = .continuous
        backplateLayer.masksToBounds = true
        backplateLayer.allowsEdgeAntialiasing = true
        backplateLayer.contentsScale = scale
        backplateLayer.borderWidth = onePixel
        backplateLayer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
        backplateLayer.zPosition = -2.5

        // 3. Front high-res poster face (z = 0.0) with delicate 1px specular bevel highlight border
        frontFaceLayer.cornerRadius = Self.cornerRadiusValue
        frontFaceLayer.cornerCurve = .continuous
        frontFaceLayer.masksToBounds = true
        frontFaceLayer.allowsEdgeAntialiasing = true
        frontFaceLayer.contentsScale = scale
        frontFaceLayer.borderWidth = onePixel
        frontFaceLayer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor
        frontFaceLayer.zPosition = 0.0

        posterContentLayer.contentsGravity = .resizeAspectFill
        posterContentLayer.contentsScale = scale
        posterContentLayer.allowsEdgeAntialiasing = true
        frontFaceLayer.addSublayer(posterContentLayer)

        // Subtle top-left specular bevel sheen catching ambient studio light
        bevelSheenLayer.type = .axial
        bevelSheenLayer.colors = [
            UIColor.white.withAlphaComponent(0.16).cgColor,
            UIColor.white.withAlphaComponent(0.03).cgColor,
            UIColor.clear.cgColor,
        ]
        bevelSheenLayer.locations = [0.0, 0.28, 0.56]
        bevelSheenLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        bevelSheenLayer.endPoint = CGPoint(x: 0.72, y: 0.68)
        frontFaceLayer.addSublayer(bevelSheenLayer)

        // Dynamic cinema specular highlight sweeping smoothly with 3D yaw, pitch & focus
        specularSheenLayer.type = .axial
        specularSheenLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.white.withAlphaComponent(0.22).cgColor,
            UIColor.white.withAlphaComponent(0.05).cgColor,
            UIColor.clear.cgColor,
        ]
        specularSheenLayer.locations = [0.0, 0.36, 0.56, 1.0]
        specularSheenLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        specularSheenLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        specularSheenLayer.opacity = 0.24
        frontFaceLayer.addSublayer(specularSheenLayer)

        // Darkening face scrim applied exclusively to background cards passing behind the focus title corridor
        titleZoneScrimLayer.backgroundColor = UIColor.black.cgColor
        titleZoneScrimLayer.opacity = 0.0
        frontFaceLayer.addSublayer(titleZoneScrimLayer)

        addSublayer(depthShadowLayer)
        addSublayer(backplateLayer)
        addSublayer(frontFaceLayer)

        updateDominantTint(UIColor(hue: 0.60, saturation: 0.44, brightness: 0.20, alpha: 1.0))
        updateGeometry(size: slabSize)
    }

    func updateGeometry(size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        slabSize = size
        let w = size.width
        let h = size.height

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        bounds = CGRect(x: 0, y: 0, width: w, height: h)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        let center = CGPoint(x: w * 0.5, y: h * 0.5)

        // Recessed shadow plane
        depthShadowLayer.bounds = CGRect(x: 0, y: 0, width: max(20, w - 6), height: max(20, h - 6))
        depthShadowLayer.position = center
        depthShadowLayer.zPosition = -7.0
        depthShadowLayer.shadowPath = UIBezierPath(
            roundedRect: depthShadowLayer.bounds,
            cornerRadius: Self.cornerRadiusValue
        ).cgPath

        // Matched continuous-corner dark metallic backplate
        backplateLayer.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        backplateLayer.position = center
        backplateLayer.zPosition = -2.5

        // Front face
        frontFaceLayer.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        frontFaceLayer.position = center
        posterContentLayer.frame = frontFaceLayer.bounds
        bevelSheenLayer.frame = frontFaceLayer.bounds
        specularSheenLayer.frame = frontFaceLayer.bounds
        titleZoneScrimLayer.frame = frontFaceLayer.bounds

        CATransaction.commit()
    }

    func setPosterImage(_ image: UIImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        posterContentLayer.contents = image?.cgImage
        CATransaction.commit()
    }

    func updateDominantTint(_ color: UIColor) {
        var h: CGFloat = 0.60
        var s: CGFloat = 0.36
        var b: CGFloat = 0.18
        var a: CGFloat = 1.0
        let topMetal: UIColor
        let midMetal: UIColor
        let bottomMetal: UIColor
        if color.getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            let sat = min(max(s * 0.72, 0.18), 0.52)
            topMetal = UIColor(hue: h, saturation: sat, brightness: min(max(b * 1.15, 0.17), 0.30), alpha: 1.0)
            midMetal = UIColor(hue: h, saturation: sat, brightness: min(max(b * 0.78, 0.11), 0.21), alpha: 1.0)
            bottomMetal = UIColor(hue: h, saturation: min(sat * 0.9, 0.44), brightness: min(max(b * 0.52, 0.07), 0.14), alpha: 1.0)
        } else {
            topMetal = UIColor(red: 0.16, green: 0.18, blue: 0.24, alpha: 1.0)
            midMetal = UIColor(red: 0.10, green: 0.11, blue: 0.15, alpha: 1.0)
            bottomMetal = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1.0)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backplateLayer.backgroundColor = midMetal.cgColor
        backplateLayer.colors = [topMetal.cgColor, midMetal.cgColor, bottomMetal.cgColor]
        CATransaction.commit()
    }

    /// Sweeps specular highlight angle & sheen intensity smoothly with the slab's live 3D orientation.
    func updateSpecular(yaw: CGFloat, pitch: CGFloat, focusWeight: CGFloat) {
        let clampedYaw = min(max(yaw, -1.2), 1.2)
        let clampedPitch = min(max(pitch, -1.0), 1.0)
        let shiftX = 0.5 + clampedYaw * 0.36
        let shiftY = 0.24 + clampedPitch * 0.28
        let yawTerm: CGFloat = abs(clampedYaw) * 0.34
        let pitchTerm: CGFloat = abs(clampedPitch) * 0.24
        let focusTerm: CGFloat = focusWeight * 0.14
        let rawOpacity: CGFloat = 0.10 + yawTerm + pitchTerm + focusTerm
        let sheenOpacity = Float(min(max(rawOpacity, 0.10), 0.68))

        specularSheenLayer.startPoint = CGPoint(x: max(0.0, shiftX - 0.52), y: max(0.0, shiftY - 0.36))
        specularSheenLayer.endPoint = CGPoint(x: min(1.0, shiftX + 0.52), y: min(1.0, shiftY + 0.64))
        specularSheenLayer.opacity = sheenOpacity

        // Crisp bevel highlight intensifies gently on the focused center card
        let bevelBorderAlpha = 0.20 + focusWeight * 0.16
        frontFaceLayer.borderColor = UIColor.white.withAlphaComponent(bevelBorderAlpha).cgColor
    }

    /// Applies face darkening when a lower passing card glides behind the bottom focus title corridor.
    func setTitleZoneDimming(_ dimming: Float) {
        titleZoneScrimLayer.opacity = min(max(dimming, 0.0), 0.78)
    }

    /// Applies opacity directly to visible child planes because `CATransformLayer` ignores its own `opacity`.
    func setSlabOpacity(_ value: Float) {
        opacity = value
        frontFaceLayer.opacity = value
        backplateLayer.opacity = value
        depthShadowLayer.opacity = value
    }
}

// MARK: - Studio Ribbon Helix V4 3D Showcase View Controller

/// Immersive dark-cinema vertical 3D Ribbon-Helix showcase for studio filmographies (Marvel / Disney / DC / Critics):
/// - True `CATransformLayer` perspective stage (`m34 = -1 / 820`) with continuous-corner metallic-backplate slabs
/// - Strict Center-Card Invariant (`rel == 0` -> `helixX = 0`, `helixY = 0`, `rotateX/Y/Z = 0°`, `posZ = +68pt`)
/// - Top-to-bottom vertical 3D spiral driven by `focusBell = exp(-(rel * rel) / 0.52)`
/// - Continuous two-finger pinch (`zoomLevel` in `0.0...1.0`) modulating curvature, vertical spacing & `0.82x...1.16x` scale
/// - Single-finger vertical/diagonal pan with 120Hz `CADisplayLink` inertia, magnetic snap & live radial color blending
public final class StudioRibbonHelixViewController: UIViewController, UIGestureRecognizerDelegate {
    private static let cinemaCanvasColor = UIColor(red: 0.035, green: 0.04, blue: 0.055, alpha: 1.0)
    private static let perspectiveDistance: CGFloat = 820.0

    private struct StudioPresetTab {
        let id: String
        let title: String
        let shortTitle: String
        let accentHex: UInt32
        let suitSymbolName: String
    }

    private struct HelixCardPose {
        let helixX: CGFloat
        let helixY: CGFloat
        let posZ: CGFloat
        let rotateX: CGFloat
        let rotateY: CGFloat
        let rotateZ: CGFloat
        let scale: CGFloat
        let focusBell: CGFloat
        let visibility: Float
        let titleCorridorDimming: CGFloat
        let opacityMultiplier: CGFloat
    }

    private struct ProjectedCardMetrics {
        let center: CGPoint
        let size: CGSize
        let posZ: CGFloat
    }

    private static let defaultStudioTabs: [StudioPresetTab] = [
        StudioPresetTab(id: "marvel", title: "漫威宇宙", shortTitle: "漫威", accentHex: 0xE62429, suitSymbolName: "suit.spade.fill"),
        StudioPresetTab(id: "disney", title: "迪士尼动画", shortTitle: "迪士尼", accentHex: 0x1D6BFF, suitSymbolName: "suit.heart.fill"),
        StudioPresetTab(id: "dc", title: "DC 电影宇宙", shortTitle: "DC", accentHex: 0x0476F2, suitSymbolName: "suit.diamond.fill"),
        StudioPresetTab(id: "douban_top", title: "口碑严选", shortTitle: "严选", accentHex: 0x00B51D, suitSymbolName: "suit.club.fill"),
    ]

    // MARK: - Configuration & State

    private let store: AppStateStore
    private let initialTitle: String?
    private let initialSubtitle: String?
    private let initialVideos: [CmsVideo]
    private var studioTabs: [StudioPresetTab] = []

    public private(set) var activePresetId: String

    private var videosByPreset: [String: [CmsVideo]] = [:]
    private var currentVideos: [CmsVideo] = []
    private var cinemaColorByVideoId: [String: UIColor] = [:]
    private var imageTokens: [PosterImageLoadToken] = []
    private var liveRefreshTask: Task<Void, Never>?

    // MARK: - 3D Stage & Physics State

    private let ambientGlowView = AmbientGlowView()
    private let stageView = UIView()
    private let helixTransformLayer = CATransformLayer()
    private let focusedCardProxyView = UIView()
    private var slabLayers: [StudioPosterSlab3DLayer] = []
    private var projectedMetrics: [ProjectedCardMetrics] = []
    private var cardSize: CGSize = CGSize(width: 176, height: 260)

    private var zoomLevel: CGFloat = 0.42
    private var targetZoomLevel: CGFloat?
    private var pinchStartZoomLevel: CGFloat = 0.42

    private var scrollPosition: CGFloat = 0.0
    private var scrollVelocity: CGFloat = 0.0
    private var targetSnapIndex: CGFloat?
    private var focusedIndex: Int = 0
    private var isPanning: Bool = false
    private var isPinching: Bool = false

    private var displayLink: CADisplayLink?
    private var lastFrameTimestamp: CFTimeInterval = 0

    // MARK: - Floating Chrome, Poker Deck Switcher & Bottom Focus HUD

    private let topFeatherView = UIView()
    private let topFeatherLayer = CAGradientLayer()
    private let topChromeBar = HelixPassthroughView()
    private let backGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let backIconView = UIImageView()

    private let pokerDeckSwitcher = CircularPokerDeckSwitcherView()
    private var pokerDeckWidthConstraint: NSLayoutConstraint?
    private var pokerDeckHeightConstraint: NSLayoutConstraint?

    private let focusTitleFeatherView = UIView()
    private let focusTitleFeatherLayer = CAGradientLayer()
    private let focusInfoContainer: UIStackView = {
        let stack = UIStackView()
        stack.layer.zPosition = 260
        return stack
    }()
    private let focusTitleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 28, weight: .bold)
        return label
    }()
    private let focusMetaLabel = UILabel()
    private let detailButton = MarcoSecondaryGlassButton(
        title: "查看详情",
        symbolName: "info.circle",
        tone: .onDarkBackdrop
    )

    private var panGesture: UIPanGestureRecognizer!
    private var pinchGesture: UIPinchGestureRecognizer!
    private var singleTapGesture: UITapGestureRecognizer!
    private var doubleTapGesture: UITapGestureRecognizer!

    // MARK: - QA Accessors (Existing V4 + Requirement 5)

    public var currentZoomLevel: CGFloat { zoomLevel }

    public func setZoomLevelForTesting(_ level: CGFloat) {
        targetZoomLevel = nil
        zoomLevel = min(max(level, 0.0), 1.0)
        if isViewLoaded {
            layoutHelixSlabs()
        }
    }

    public var cardCount: Int { currentVideos.count }

    public var focusedVideo: CmsVideo? {
        guard !currentVideos.isEmpty else { return nil }
        let idx = min(max(focusedIndex, 0), currentVideos.count - 1)
        return currentVideos[idx]
    }

    public var isHelixStageActive: Bool {
        isViewLoaded
            && helixTransformLayer.superlayer != nil
            && abs(helixTransformLayer.sublayerTransform.m34) > 0.0001
    }

    public var hasLegacyEdgeStripLayersForTesting: Bool { false }

    public var hasHintPillForTesting: Bool { false }

    public var focusTitleFontSizeForTesting: CGFloat {
        focusTitleLabel.font.pointSize
    }

    public var focusTitleZPositionForTesting: CGFloat {
        focusInfoContainer.layer.zPosition
    }

    public var pokerDeckSwitcherViewForTesting: UIView {
        pokerDeckSwitcher
    }

    public var pokerDeckScaleForTesting: CGFloat {
        pokerDeckSwitcher.deckScale
    }

    public func applyPokerDeckPinchScaleForTesting(_ scale: CGFloat) {
        pokerDeckSwitcher.applyPinchScale(scale, animated: false)
        updatePokerDeckSizeConstraints(preferred: pokerDeckSwitcher.preferredContainerSize(forScale: pokerDeckSwitcher.deckScale))
        if isViewLoaded {
            view.setNeedsLayout()
            view.layoutIfNeeded()
        }
    }

    public var centerCardRotationForTesting: (x: CGFloat, y: CGFloat, z: CGFloat) {
        let rel = CGFloat(focusedIndex) - scrollPosition
        let pose = computeHelixPose(rel: rel, zoom: zoomLevel)
        return (x: pose.rotateX, y: pose.rotateY, z: pose.rotateZ)
    }

    public var centerCardElevationZForTesting: CGFloat {
        let rel = CGFloat(focusedIndex) - scrollPosition
        let pose = computeHelixPose(rel: rel, zoom: zoomLevel)
        return pose.posZ
    }

    public override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    // MARK: - Initializers

    public init(
        store: AppStateStore = .shared,
        initialPresetId: String,
        initialTitle: String? = nil,
        initialSubtitle: String? = nil,
        initialVideos: [CmsVideo] = []
    ) {
        self.store = store
        let trimmed = initialPresetId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.activePresetId = trimmed.isEmpty ? "marvel" : trimmed
        self.initialTitle = initialTitle
        self.initialSubtitle = initialSubtitle
        self.initialVideos = initialVideos
        super.init(nibName: nil, bundle: nil)
        buildStudioTabList()
    }

    public required init?(coder: NSCoder) {
        self.store = .shared
        self.activePresetId = "marvel"
        self.initialTitle = nil
        self.initialSubtitle = nil
        self.initialVideos = []
        super.init(coder: coder)
        buildStudioTabList()
    }

    deinit {
        stopAndInvalidateDisplayLink()
        cancelAllImageLoads()
        liveRefreshTask?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    private func buildStudioTabList() {
        var tabs = Self.defaultStudioTabs
        if !tabs.contains(where: { $0.id == activePresetId }) {
            let matchedSpec = CuratedDiscoveryService.modules.first(where: { $0.id == activePresetId })
            let tabTitle = (initialTitle?.isEmpty == false ? initialTitle! : nil)
                ?? matchedSpec?.title
                ?? "影业精选"
            let shortName = String(tabTitle.prefix(3))
            let hex = matchedSpec?.accentHex ?? 0x0A84FF
            tabs.insert(
                StudioPresetTab(
                    id: activePresetId,
                    title: tabTitle,
                    shortTitle: shortName,
                    accentHex: hex,
                    suitSymbolName: "star.fill"
                ),
                at: 0
            )
        }
        studioTabs = tabs
    }

    // MARK: - Lifecycle

    public override func viewDidLoad() {
        super.viewDidLoad()
        // Force dark cinema presentation even when system appearance is Light Mode
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = Self.cinemaCanvasColor
        accessibilityLabel = initialTitle ?? "制片厂画廊"

        setupHierarchy()
        setupGestures()
        hydrateImmediateData()
        loadStudioPreset(activePresetId, animated: false)
        refreshLiveIfNeeded()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        marcoRootCoordinator?.setDockOwner(.hidden, animated: animated)
        updateLiveInterpolatedAmbientGlow()
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        pauseDisplayLink()
        if isMovingFromParent {
            marcoRootCoordinator?.setDockOwner(.home, animated: animated)
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateFeatherFrames()
        updatePokerDeckSizeConstraints(
            preferred: pokerDeckSwitcher.preferredContainerSize(forScale: pokerDeckSwitcher.deckScale)
        )
        updateStagePerspectiveAndCardMetrics()
        layoutHelixSlabs()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateFocusTitleTypography()
            updateStagePerspectiveAndCardMetrics()
            layoutHelixSlabs()
        }
    }

    // MARK: - Hierarchy Setup

    private func setupHierarchy() {
        // Layer 0: Unconditional full-bleed radial dark cinema backdrop (strictly behind all 3D slabs)
        ambientGlowView.translatesAutoresizingMaskIntoConstraints = false
        ambientGlowView.isHidden = false
        ambientGlowView.layer.zPosition = -900
        ambientGlowView.configureStudioRadialBackdrop(animated: false)
        view.addSubview(ambientGlowView)

        // Layer 1: Full-bleed 3D perspective stage (posZ max is +68)
        stageView.translatesAutoresizingMaskIntoConstraints = false
        stageView.backgroundColor = .clear
        stageView.clipsToBounds = false
        stageView.layer.zPosition = 0
        stageView.accessibilityIdentifier = "marco.studio_helix.stage"
        view.addSubview(stageView)

        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / Self.perspectiveDistance
        helixTransformLayer.sublayerTransform = perspective
        stageView.layer.addSublayer(helixTransformLayer)

        // Invisible frame proxy matching focused 3D card for MarcoZoomTransitionHelper
        focusedCardProxyView.backgroundColor = .clear
        focusedCardProxyView.isUserInteractionEnabled = false
        focusedCardProxyView.layer.cornerRadius = StudioPosterSlab3DLayer.cornerRadiusValue
        focusedCardProxyView.layer.cornerCurve = .continuous
        stageView.addSubview(focusedCardProxyView)

        // Layer 2: Soft borderless dark cinema top-edge feather (elevated cleanly above all 3D slabs)
        topFeatherView.translatesAutoresizingMaskIntoConstraints = false
        topFeatherView.backgroundColor = .clear
        topFeatherView.isUserInteractionEnabled = false
        topFeatherView.layer.zPosition = 240
        topFeatherLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        topFeatherLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        topFeatherLayer.locations = [0.0, 0.55, 1.0]
        topFeatherLayer.colors = [
            Self.cinemaCanvasColor.withAlphaComponent(0.84).cgColor,
            Self.cinemaCanvasColor.withAlphaComponent(0.38).cgColor,
            Self.cinemaCanvasColor.withAlphaComponent(0.0).cgColor,
        ]
        topFeatherView.layer.addSublayer(topFeatherLayer)
        view.addSubview(topFeatherView)

        // Layer 3: Soft borderless dark feathered backdrop behind bottom focus title corridor (zero border, zero box)
        focusTitleFeatherView.translatesAutoresizingMaskIntoConstraints = false
        focusTitleFeatherView.backgroundColor = .clear
        focusTitleFeatherView.isUserInteractionEnabled = false
        focusTitleFeatherView.layer.zPosition = 240
        focusTitleFeatherLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        focusTitleFeatherLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        focusTitleFeatherLayer.locations = [0.0, 0.38, 0.74, 1.0]
        focusTitleFeatherLayer.colors = [
            UIColor.black.withAlphaComponent(0.0).cgColor,
            UIColor.black.withAlphaComponent(0.56).cgColor,
            UIColor.black.withAlphaComponent(0.84).cgColor,
            UIColor.black.withAlphaComponent(0.94).cgColor,
        ]
        focusTitleFeatherView.layer.addSublayer(focusTitleFeatherLayer)
        view.addSubview(focusTitleFeatherView)

        // Layer 4: Bottom Focus HUD (Large Unobstructed Title 28-30pt + Metadata + Quick Detail CTA, strictly above slabs)
        focusInfoContainer.translatesAutoresizingMaskIntoConstraints = false
        focusInfoContainer.axis = .vertical
        focusInfoContainer.alignment = .center
        focusInfoContainer.spacing = 8
        focusInfoContainer.layer.zPosition = 260
        view.addSubview(focusInfoContainer)

        updateFocusTitleTypography()
        focusTitleLabel.textColor = .white
        focusTitleLabel.textAlignment = .center
        focusTitleLabel.numberOfLines = 2
        focusTitleLabel.lineBreakMode = .byTruncatingTail
        focusTitleLabel.layer.shadowColor = UIColor.black.cgColor
        focusTitleLabel.layer.shadowOpacity = 0.76
        focusTitleLabel.layer.shadowOffset = CGSize(width: 0, height: 3)
        focusTitleLabel.layer.shadowRadius = 14
        focusTitleLabel.accessibilityIdentifier = "marco.studio_helix.focus_title"

        focusMetaLabel.font = MarcoTypography.monospacedDigits(size: 13.5, weight: .medium, textStyle: .footnote)
        focusMetaLabel.textColor = UIColor.white.withAlphaComponent(0.86)
        focusMetaLabel.textAlignment = .center
        focusMetaLabel.numberOfLines = 1

        detailButton.addTarget(self, action: #selector(handleOpenFocusedDetail), for: .touchUpInside)
        detailButton.accessibilityIdentifier = "marco.studio_helix.detail_button"

        focusInfoContainer.addArrangedSubview(focusTitleLabel)
        focusInfoContainer.addArrangedSubview(focusMetaLabel)
        focusInfoContainer.addArrangedSubview(detailButton)
        focusInfoContainer.setCustomSpacing(12, after: focusMetaLabel)

        // Layer 5: Floating Top-Left Chrome Bar (Safe-Area Bound Back Button)
        topChromeBar.translatesAutoresizingMaskIntoConstraints = false
        topChromeBar.backgroundColor = .clear
        topChromeBar.layer.zPosition = 280
        view.addSubview(topChromeBar)

        backGlassButton.translatesAutoresizingMaskIntoConstraints = false
        backGlassButton.isAccessibilityElement = true
        backGlassButton.accessibilityTraits = .button
        backGlassButton.accessibilityLabel = "返回"
        backGlassButton.accessibilityIdentifier = "marco.studio_helix.back"
        let backTap = UITapGestureRecognizer(target: self, action: #selector(handleBackTapped))
        backGlassButton.addGestureRecognizer(backTap)
        topChromeBar.addSubview(backGlassButton)

        backIconView.translatesAutoresizingMaskIntoConstraints = false
        backIconView.image = MarcoSymbols.image("chevron.left", pointSize: 16, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        backIconView.tintColor = .white
        backIconView.contentMode = .scaleAspectFit
        backIconView.isUserInteractionEnabled = false
        backGlassButton.contentView.addSubview(backIconView)

        // Layer 6: Top-Right 3D Circular Poker Deck Studio Switcher (Highest Z-Order)
        pokerDeckSwitcher.translatesAutoresizingMaskIntoConstraints = false
        pokerDeckSwitcher.layer.zPosition = 300
        pokerDeckSwitcher.accessibilityIdentifier = "marco.studio_helix.poker_deck"
        pokerDeckSwitcher.onSelectStudio = { [weak self] presetId in
            self?.switchStudio(to: presetId)
        }
        pokerDeckSwitcher.onPreferredSizeChanged = { [weak self] preferredSize in
            self?.updatePokerDeckSizeConstraints(preferred: preferredSize)
        }
        view.addSubview(pokerDeckSwitcher)

        let deckTabs = studioTabs.map { tab in
            CircularPokerDeckSwitcherView.StudioTab(
                id: tab.id,
                shortTitle: tab.shortTitle,
                fullTitle: tab.title,
                accentColor: Self.color(fromHex: tab.accentHex),
                suitSymbolName: tab.suitSymbolName
            )
        }
        pokerDeckSwitcher.configure(tabs: deckTabs, selectedId: activePresetId)

        let initialDeckSize = pokerDeckSwitcher.preferredContainerSize(forScale: pokerDeckSwitcher.deckScale)
        let deckW = pokerDeckSwitcher.widthAnchor.constraint(equalToConstant: initialDeckSize.width)
        let deckH = pokerDeckSwitcher.heightAnchor.constraint(equalToConstant: initialDeckSize.height)
        pokerDeckWidthConstraint = deckW
        pokerDeckHeightConstraint = deckH

        NSLayoutConstraint.activate([
            ambientGlowView.topAnchor.constraint(equalTo: view.topAnchor),
            ambientGlowView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ambientGlowView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ambientGlowView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stageView.topAnchor.constraint(equalTo: view.topAnchor),
            stageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stageView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            topFeatherView.topAnchor.constraint(equalTo: view.topAnchor),
            topFeatherView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topFeatherView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topFeatherView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 96),

            focusTitleFeatherView.topAnchor.constraint(equalTo: focusInfoContainer.topAnchor, constant: -68),
            focusTitleFeatherView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            focusTitleFeatherView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            focusTitleFeatherView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Safe-area bound horizontal chrome for notch & Dynamic Island landscape protection
            topChromeBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            topChromeBar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            topChromeBar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            topChromeBar.heightAnchor.constraint(equalToConstant: 44),

            backGlassButton.leadingAnchor.constraint(equalTo: topChromeBar.leadingAnchor),
            backGlassButton.centerYAnchor.constraint(equalTo: topChromeBar.centerYAnchor),
            backGlassButton.widthAnchor.constraint(equalToConstant: 40),
            backGlassButton.heightAnchor.constraint(equalToConstant: 40),

            backIconView.centerXAnchor.constraint(equalTo: backGlassButton.contentView.centerXAnchor, constant: -1),
            backIconView.centerYAnchor.constraint(equalTo: backGlassButton.contentView.centerYAnchor),
            backIconView.widthAnchor.constraint(equalToConstant: 18),
            backIconView.heightAnchor.constraint(equalToConstant: 18),

            // Top-right safe area pinned 3D Circular Poker Deck Switcher
            pokerDeckSwitcher.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            pokerDeckSwitcher.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            deckW,
            deckH,

            focusInfoContainer.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            focusInfoContainer.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            focusInfoContainer.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            focusInfoContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 500),
            focusInfoContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
        ])
    }

    private func updateFocusTitleTypography() {
        let isRegular = traitCollection.horizontalSizeClass == .regular
        focusTitleLabel.font = isRegular
            ? UIFont.systemFont(ofSize: 30, weight: .heavy)
            : UIFont.systemFont(ofSize: 28, weight: .bold)
    }

    private func updatePokerDeckSizeConstraints(preferred: CGSize) {
        let safeW = view.safeAreaLayoutGuide.layoutFrame.width
        let safeH = view.safeAreaLayoutGuide.layoutFrame.height
        let maxW: CGFloat = safeW > 120 ? min(safeW - 84.0, 232.0) : 232.0
        let maxH: CGFloat = safeH > 160 ? min(safeH * 0.28, 152.0) : 152.0
        let clampedW = min(max(preferred.width, 96.0), max(maxW, 96.0))
        let clampedH = min(max(preferred.height, 64.0), max(maxH, 64.0))
        pokerDeckWidthConstraint?.constant = clampedW
        pokerDeckHeightConstraint?.constant = clampedH
    }

    private func updateFeatherFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topFeatherLayer.frame = topFeatherView.bounds
        focusTitleFeatherLayer.frame = focusTitleFeatherView.bounds
        CATransaction.commit()
    }

    private func updateStagePerspectiveAndCardMetrics() {
        let bounds = stageView.bounds
        guard bounds.width > 1, bounds.height > 1 else { return }

        let isRegular = traitCollection.horizontalSizeClass == .regular
        let rawW: CGFloat = isRegular
            ? min(max(floor(min(bounds.width, bounds.height) * 0.27), 184), 232)
            : min(max(floor(bounds.width * 0.44), 152), 190)
        let maxSafeHeight = max(floor(bounds.height * 0.36), 196)
        let unclampedH = round(rawW * 1.48)
        let h = min(unclampedH, maxSafeHeight)
        let w = (h < unclampedH) ? round(h / 1.48) : rawW
        let nextSize = CGSize(width: w, height: h)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        helixTransformLayer.frame = bounds
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / Self.perspectiveDistance
        helixTransformLayer.sublayerTransform = perspective
        CATransaction.commit()

        if abs(nextSize.width - cardSize.width) > 0.5 || abs(nextSize.height - cardSize.height) > 0.5 {
            cardSize = nextSize
            for slab in slabLayers {
                slab.updateGeometry(size: cardSize)
            }
        }
    }

    // MARK: - Gestures (Vertical/Diagonal Pan + Pinch + Left-Edge Pop + Poker Deck Yielding)

    private func setupGestures() {
        panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        panGesture.delegate = self
        panGesture.maximumNumberOfTouches = 2
        stageView.addGestureRecognizer(panGesture)

        pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinchGesture.delegate = self
        stageView.addGestureRecognizer(pinchGesture)

        doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapGesture.numberOfTapsRequired = 2
        doubleTapGesture.delegate = self
        stageView.addGestureRecognizer(doubleTapGesture)

        singleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTapGesture.numberOfTapsRequired = 1
        singleTapGesture.delegate = self
        singleTapGesture.require(toFail: doubleTapGesture)
        stageView.addGestureRecognizer(singleTapGesture)
    }

    private func gestureBeginsInsidePokerDeck(_ gesture: UIGestureRecognizer) -> Bool {
        let deckHitRect = pokerDeckSwitcher.bounds.insetBy(dx: -12, dy: -12)
        let touchCount = gesture.numberOfTouches
        if touchCount > 0 {
            for idx in 0..<touchCount {
                let pt = gesture.location(ofTouch: idx, in: pokerDeckSwitcher)
                if deckHitRect.contains(pt) {
                    return true
                }
            }
        }
        let centerPt = gesture.location(in: pokerDeckSwitcher)
        return deckHitRect.contains(centerPt)
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureBeginsInsidePokerDeck(gestureRecognizer) {
            return false
        }
        if gestureRecognizer === panGesture {
            let startX = gestureRecognizer.location(in: view).x
            // Preserve UIKit left-edge 28pt interactive pop swipe cleanly
            if startX < 28.0 {
                return false
            }
        }
        return true
    }

    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        let pair = (gestureRecognizer, otherGestureRecognizer)
        if (pair.0 === panGesture && pair.1 === pinchGesture)
            || (pair.0 === pinchGesture && pair.1 === panGesture)
        {
            return true
        }
        return false
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard !currentVideos.isEmpty else { return }
        let maxIndex = CGFloat(max(0, currentVideos.count - 1))
        let spacingScale = max(verticalStep(forZoom: zoomLevel), 96.0)

        switch gesture.state {
        case .began:
            isPanning = true
            scrollVelocity = 0
            targetSnapIndex = nil
            pauseDisplayLink()

        case .changed:
            let translation = gesture.translation(in: stageView)
            gesture.setTranslation(.zero, in: stageView)
            // Vertical primary axis + gentle diagonal X contribution
            let combinedDelta = translation.y + translation.x * 0.25
            let deltaCards = -combinedDelta / spacingScale
            var next = scrollPosition + deltaCards
            if next < 0 {
                next = next * 0.35
            } else if next > maxIndex {
                next = maxIndex + (next - maxIndex) * 0.35
            }
            scrollPosition = next
            updateFocusedIndexFromScrollPosition(haptic: true)
            updateLiveInterpolatedAmbientGlow()
            layoutHelixSlabs()

        case .ended, .cancelled, .failed:
            isPanning = false
            let velocity = gesture.velocity(in: stageView)
            let combinedVel = velocity.y + velocity.x * 0.25
            let rawCardVel = -combinedVel / spacingScale
            scrollVelocity = min(max(rawCardVel, -14.0), 14.0)
            if abs(scrollVelocity) < 0.32 {
                scrollVelocity = 0
                targetSnapIndex = min(max(round(scrollPosition), 0), maxIndex)
            }
            ensureDisplayLinkRunning()

        default:
            break
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            isPinching = true
            targetZoomLevel = nil
            pinchStartZoomLevel = zoomLevel

        case .changed:
            let scale = max(gesture.scale, 0.22)
            let delta = CGFloat(log2(Double(scale))) * 0.62
            zoomLevel = min(max(pinchStartZoomLevel + delta, 0.0), 1.0)
            layoutHelixSlabs()

        case .ended, .cancelled, .failed:
            isPinching = false
            if zoomLevel < 0.05 {
                targetZoomLevel = 0.0
                ensureDisplayLinkRunning()
            } else if zoomLevel > 0.95 {
                targetZoomLevel = 1.0
                ensureDisplayLinkRunning()
            }

        default:
            break
        }
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        MarcoHaptics.light()
        let nextTarget: CGFloat = (zoomLevel < 0.55) ? 0.96 : 0.16
        if UIAccessibility.isReduceMotionEnabled {
            targetZoomLevel = nil
            zoomLevel = nextTarget
            layoutHelixSlabs()
        } else {
            targetZoomLevel = nextTarget
            ensureDisplayLinkRunning()
        }
    }

    @objc private func handleSingleTap(_ gesture: UITapGestureRecognizer) {
        guard !currentVideos.isEmpty else { return }
        let tapPoint = gesture.location(in: stageView)

        var bestIndex: Int?
        var bestDepth: CGFloat = -CGFloat.greatestFiniteMagnitude

        let count = min(projectedMetrics.count, currentVideos.count)
        for idx in 0..<count {
            let rel = abs(CGFloat(idx) - scrollPosition)
            guard rel <= 5.5 else { continue }
            let m = projectedMetrics[idx]
            let halfW = max(m.size.width * 0.54, 48.0)
            let halfH = max(m.size.height * 0.54, 68.0)
            let hitX = abs(tapPoint.x - m.center.x) <= halfW
            let hitY = abs(tapPoint.y - m.center.y) <= halfH
            if hitX && hitY && m.posZ > bestDepth {
                bestDepth = m.posZ
                bestIndex = idx
            }
        }

        guard let tappedIdx = bestIndex else { return }
        MarcoHaptics.selection()
        if tappedIdx != focusedIndex {
            scrollVelocity = 0
            if UIAccessibility.isReduceMotionEnabled {
                scrollPosition = CGFloat(tappedIdx)
                targetSnapIndex = nil
                updateFocusedIndexFromScrollPosition(haptic: false)
                updateLiveInterpolatedAmbientGlow()
                layoutHelixSlabs()
            } else {
                targetSnapIndex = CGFloat(tappedIdx)
                ensureDisplayLinkRunning()
            }
        } else {
            openDetailForFocusedVideo()
        }
    }

    // MARK: - On-Demand 120Hz CADisplayLink Physics

    private func ensureDisplayLinkRunning() {
        if displayLink == nil {
            let proxy = HelixDisplayLinkProxy(owner: self)
            let link = CADisplayLink(target: proxy, selector: #selector(HelixDisplayLinkProxy.step(_:)))
            if #available(iOS 15.0, *) {
                link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            }
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        lastFrameTimestamp = 0
        displayLink?.isPaused = false
    }

    private func pauseDisplayLink() {
        displayLink?.isPaused = true
        lastFrameTimestamp = 0
    }

    private func stopAndInvalidateDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        lastFrameTimestamp = 0
    }

    fileprivate func handleDisplayLinkTick(_ link: CADisplayLink) {
        guard !currentVideos.isEmpty else {
            pauseDisplayLink()
            return
        }

        let dt: CGFloat
        if lastFrameTimestamp > 0 {
            dt = CGFloat(min(max(link.timestamp - lastFrameTimestamp, 1.0 / 240.0), 1.0 / 30.0))
        } else {
            dt = 1.0 / 120.0
        }
        lastFrameTimestamp = link.timestamp

        let maxIndex = CGFloat(max(0, currentVideos.count - 1))

        if !isPanning {
            if let snap = targetSnapIndex {
                let diff = snap - scrollPosition
                if abs(diff) < 0.002 {
                    scrollPosition = snap
                    targetSnapIndex = nil
                    scrollVelocity = 0
                } else {
                    scrollPosition += diff * (1.0 - exp(-12.5 * dt))
                }
            } else {
                scrollPosition += scrollVelocity * dt
                scrollVelocity *= pow(0.06, dt)

                if scrollPosition < 0 {
                    scrollPosition += (0 - scrollPosition) * (1.0 - exp(-16.0 * dt))
                    scrollVelocity *= 0.65
                } else if scrollPosition > maxIndex {
                    scrollPosition += (maxIndex - scrollPosition) * (1.0 - exp(-16.0 * dt))
                    scrollVelocity *= 0.65
                }

                if abs(scrollVelocity) < 0.28 {
                    scrollVelocity = 0
                    targetSnapIndex = min(max(round(scrollPosition), 0), maxIndex)
                }
            }
        }

        if !isPinching, let targetZ = targetZoomLevel {
            let diffZ = targetZ - zoomLevel
            if abs(diffZ) < 0.002 {
                zoomLevel = targetZ
                targetZoomLevel = nil
            } else {
                zoomLevel += diffZ * (1.0 - exp(-11.0 * dt))
            }
        }

        updateFocusedIndexFromScrollPosition(haptic: true)
        updateLiveInterpolatedAmbientGlow()
        layoutHelixSlabs()

        let scrollSettled = !isPanning && targetSnapIndex == nil && abs(scrollVelocity) < 0.005
        let zoomSettled = !isPinching && targetZoomLevel == nil
        if scrollSettled && zoomSettled {
            pauseDisplayLink()
        }
    }

    // MARK: - Top-to-Bottom Vertical 3D Helix Parametric Math

    private func verticalStep(forZoom z: CGFloat) -> CGFloat {
        let clampedZ = min(max(z, 0.0), 1.0)
        // Vertical spacing increases smoothly as zoomLevel rises
        return cardSize.height * (0.44 + 0.44 * clampedZ)
    }

    private func computeHelixPose(rel: CGFloat, zoom: CGFloat) -> HelixCardPose {
        let z = min(max(zoom, 0.0), 1.0)
        let absRel = abs(rel)
        let clampedRel = min(max(rel, -5.0), 5.0)

        // Strict Gaussian bell focus weight & spiral factor:
        // At rel == 0 -> focusBell == 1.0, spiralFactor == 0.0
        let focusBell = exp(-(rel * rel) / 0.52)
        let spiralFactor = 1.0 - focusBell

        // Pinch-linked curvature (tighter/steeper spiral when zoomed out, gentler when zoomed in)
        let helixRadius = cardSize.width * (0.76 - 0.46 * z)
        let swirlRate: CGFloat = 0.78 - 0.36 * z
        let helixAngle = clampedRel * swirlRate
        let stepY = verticalStep(forZoom: z)

        // Top-to-bottom vertical helix coordinates (strictly 0, 0 at rel == 0)
        let helixX = sin(helixAngle) * helixRadius * spiralFactor
        let helixY = rel * stepY

        // Depth recession + center focus elevation (strictly +68pt at rel == 0)
        let depthStep: CGFloat = 86.0 - 24.0 * z
        let spiralRecedeZ = -absRel * depthStep * spiralFactor
        let focusLiftZ = focusBell * 68.0
        let posZ = spiralRecedeZ + focusLiftZ

        // Helical 3D orientation (strictly 0°, 0°, 0° at rel == 0)
        let pitchStrength: CGFloat = 0.24 - 0.11 * z
        let normalizedPitchRel = min(max(rel / 2.6, -1.0), 1.0)
        let rotateX = normalizedPitchRel * pitchStrength * spiralFactor

        let yawStrength: CGFloat = 0.52 - 0.24 * z
        let rotateY = -sin(helixAngle) * yawStrength * spiralFactor

        let rollStrength: CGFloat = 0.16 - 0.08 * z
        let rotateZ = sin(helixAngle) * rollStrength * spiralFactor

        // Pinch-linked card scale spanning 0.82x...1.16x with gentle peripheral depth taper
        let baseZoomScale: CGFloat = 0.82 + 0.34 * z
        let depthTaper: CGFloat = 1.0 - min(absRel * 0.055, 0.28) * spiralFactor
        let scale = baseZoomScale * depthTaper

        let visibility: Float
        if absRel > 6.4 {
            visibility = 0.0
        } else if absRel > 4.5 {
            visibility = Float(max(0.0, 1.0 - (absRel - 4.5) / 1.9))
        } else {
            visibility = 1.0
        }

        // Baseline lower-corridor occlusion attenuation (focused center card abs(rel) < 0.35 stays 100% crisp)
        let titleCorridorDimming: CGFloat
        let opacityMultiplier: CGFloat
        if rel > 0.35 {
            let lowerRamp = min(max((rel - 0.35) / 0.85, 0.0), 1.0)
            let smoothRamp = lowerRamp * lowerRamp * (3.0 - 2.0 * lowerRamp)
            titleCorridorDimming = smoothRamp * 0.72
            opacityMultiplier = 1.0 - smoothRamp * 0.78
        } else {
            titleCorridorDimming = 0.0
            opacityMultiplier = 1.0
        }

        return HelixCardPose(
            helixX: helixX,
            helixY: helixY,
            posZ: posZ,
            rotateX: rotateX,
            rotateY: rotateY,
            rotateZ: rotateZ,
            scale: scale,
            focusBell: focusBell,
            visibility: visibility,
            titleCorridorDimming: titleCorridorDimming,
            opacityMultiplier: opacityMultiplier
        )
    }

    private func layoutHelixSlabs() {
        let bounds = stageView.bounds
        guard bounds.width > 1, bounds.height > 1, !slabLayers.isEmpty else { return }

        let z = min(max(zoomLevel, 0.0), 1.0)
        let cardW = cardSize.width
        let cardH = cardSize.height

        // Center stage slightly above vertical midpoint to leave generous breathing room for large bottom Focus Title
        let isRegular = traitCollection.horizontalSizeClass == .regular
        let stageCenterX = bounds.midX
        let stageCenterY = bounds.midY - (isRegular ? 28.0 : 40.0)

        let titleZoneGuardY: CGFloat
        if focusInfoContainer.frame.height > 1.0 {
            titleZoneGuardY = focusInfoContainer.frame.minY - 24.0
        } else {
            titleZoneGuardY = bounds.height * 0.68
        }
        let corridorDepthSpan = max(bounds.height - titleZoneGuardY, 120.0)

        if projectedMetrics.count != slabLayers.count {
            projectedMetrics = Array(
                repeating: ProjectedCardMetrics(center: .zero, size: .zero, posZ: -999),
                count: slabLayers.count
            )
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for (index, slab) in slabLayers.enumerated() {
            let rel = CGFloat(index) - scrollPosition
            let pose = computeHelixPose(rel: rel, zoom: z)

            // Perspective-projected 2D center & frame for accurate tap hit-testing, occlusion dimming & zoom proxy
            let perspFactor = Self.perspectiveDistance / max(Self.perspectiveDistance - pose.posZ, 160.0)
            let projX = stageCenterX + pose.helixX * perspFactor
            let projY = stageCenterY + pose.helixY * perspFactor
            let projW = cardW * pose.scale * perspFactor
            let projH = cardH * pose.scale * perspFactor
            let projMaxY = projY + projH * 0.5

            projectedMetrics[index] = ProjectedCardMetrics(
                center: CGPoint(x: projX, y: projY),
                size: CGSize(width: projW, height: projH),
                posZ: pose.posZ
            )

            // Smooth title-corridor dimming for lower cards (rel > 0.35); center card (abs(rel) < 0.35) stays 100% bright
            let resolvedOpacityMult: CGFloat
            let resolvedScrimDimming: Float
            if rel > 0.35 {
                let lowerWeight = min(max((rel - 0.35) / 0.50, 0.0), 1.0)
                let rawOverlap = (projMaxY - titleZoneGuardY) / (corridorDepthSpan * 0.62)
                let clampedOverlap = min(max(rawOverlap, 0.0), 1.0)
                let smoothOverlap = clampedOverlap * clampedOverlap * (3.0 - 2.0 * clampedOverlap)
                let geometricDim: CGFloat = lowerWeight * smoothOverlap
                let normalizedPoseDim: CGFloat = pose.titleCorridorDimming / 0.72
                let poseOverlapDim: CGFloat = normalizedPoseDim * smoothOverlap
                let combinedDim: CGFloat = max(geometricDim, poseOverlapDim)
                let clampedDim = min(max(combinedDim, 0.0), 1.0)
                // Attenuate opacity smoothly down to ~0.20 (within 0.16...0.26 behind title) + darken face scrim up to 0.72
                let geoOpacityMult = 1.0 - clampedDim * 0.80
                resolvedOpacityMult = min(max(geoOpacityMult, 0.18), 1.0)
                resolvedScrimDimming = Float(clampedDim * 0.72)
            } else {
                resolvedOpacityMult = 1.0
                resolvedScrimDimming = 0.0
            }

            let finalOpacity = Float(CGFloat(pose.visibility) * resolvedOpacityMult)

            slab.position = CGPoint(x: stageCenterX, y: stageCenterY)
            // Keep slab.zPosition == 0 so CATransform3DTranslate carries true Z without double-applying depth!
            slab.zPosition = 0
            slab.isHidden = (pose.visibility <= 0.01)
            slab.setSlabOpacity(finalOpacity)
            slab.setTitleZoneDimming(resolvedScrimDimming)

            if !slab.isHidden {
                var transform = CATransform3DIdentity
                transform = CATransform3DTranslate(transform, pose.helixX, pose.helixY, pose.posZ)
                transform = CATransform3DRotate(transform, pose.rotateY, 0, 1, 0)
                transform = CATransform3DRotate(transform, pose.rotateX, 1, 0, 0)
                transform = CATransform3DRotate(transform, pose.rotateZ, 0, 0, 1)
                transform = CATransform3DScale(transform, pose.scale, pose.scale, 1.0)
                slab.transform = transform
                slab.updateSpecular(yaw: pose.rotateY, pitch: pose.rotateX, focusWeight: pose.focusBell)
            }

            if index == focusedIndex {
                focusedCardProxyView.frame = CGRect(
                    x: projX - projW * 0.5,
                    y: projY - projH * 0.5,
                    width: projW,
                    height: projH
                )
            }
        }

        CATransaction.commit()
    }

    // MARK: - Studio Data Hydration & Switching

    private func hydrateImmediateData() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            let demo = SimulatorDemoFixtures.videos
            for (idx, tab) in studioTabs.enumerated() {
                let shift = idx % max(demo.count, 1)
                videosByPreset[tab.id] = Array(demo.dropFirst(shift) + demo.prefix(shift))
            }
            if !initialVideos.isEmpty {
                videosByPreset[activePresetId] = initialVideos
            }
            return
        }
        #endif

        _ = CuratedDiscoveryService.warmFromDisk()
        for spec in CuratedDiscoveryService.modules {
            let items = CuratedDiscoveryService.peekModule(spec)
            videosByPreset[spec.id] = items.isEmpty ? spec.seedItems : items
        }
        if !initialVideos.isEmpty {
            videosByPreset[activePresetId] = initialVideos
        }
    }

    private func refreshLiveIfNeeded() {
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode { return }
        #endif

        liveRefreshTask?.cancel()
        liveRefreshTask = Task { [weak self] in
            let fetched = await CuratedDiscoveryService.refreshAllModules(forceRefresh: false)
            await MainActor.run { [weak self] in
                guard let self = self, !Task.isCancelled else { return }
                var activeUpdated = false
                for mod in fetched where !mod.items.isEmpty {
                    self.videosByPreset[mod.id] = mod.items
                    if mod.id == self.activePresetId {
                        activeUpdated = true
                    }
                }
                if activeUpdated {
                    self.loadStudioPreset(self.activePresetId, animated: false, preserveFocus: true)
                }
            }
        }
    }

    private func switchStudio(to presetId: String) {
        guard presetId != activePresetId else { return }
        loadStudioPreset(presetId, animated: true, preserveFocus: false)
    }

    private func loadStudioPreset(_ presetId: String, animated: Bool, preserveFocus: Bool = false) {
        activePresetId = presetId
        pokerDeckSwitcher.selectStudio(id: presetId, animated: animated)

        let resolved: [CmsVideo]
        if let hit = videosByPreset[presetId], !hit.isEmpty {
            resolved = hit
        } else if let spec = CuratedDiscoveryService.modules.first(where: { $0.id == presetId }), !spec.seedItems.isEmpty {
            resolved = spec.seedItems
        } else {
            #if DEBUG || targetEnvironment(simulator)
            resolved = SimulatorDemoFixtures.videos
            #else
            resolved = CuratedDiscoveryService.modules.first?.seedItems ?? []
            #endif
        }

        var seen = Set<String>()
        currentVideos = resolved.filter { seen.insert($0.id).inserted }

        let initialFocus = preserveFocus
            ? min(focusedIndex, max(0, currentVideos.count - 1))
            : min(2, max(0, currentVideos.count - 1))

        focusedIndex = initialFocus
        scrollPosition = CGFloat(initialFocus)
        scrollVelocity = 0
        targetSnapIndex = nil
        pauseDisplayLink()

        rebuildSlabLayers()
        updateFocusHudText()
        if animated {
            ambientGlowView.setDominantColor(resolvedCinemaColor(at: focusedIndex), animated: true)
        } else {
            updateLiveInterpolatedAmbientGlow()
        }
        layoutHelixSlabs()
    }

    private func cancelAllImageLoads() {
        imageTokens.forEach { $0.cancel() }
        imageTokens.removeAll()
    }

    private func rebuildSlabLayers() {
        cancelAllImageLoads()
        for slab in slabLayers {
            slab.removeFromSuperlayer()
        }
        slabLayers.removeAll()

        let expectedPreset = activePresetId
        let fallbackTint = activePresetCinemaAccent()

        for (index, video) in currentVideos.enumerated() {
            let slab = StudioPosterSlab3DLayer()
            slab.updateDominantTint(cinemaColorByVideoId[video.id] ?? fallbackTint)
            slab.updateGeometry(size: cardSize)
            helixTransformLayer.addSublayer(slab)
            slabLayers.append(slab)

            // Fast-path sync memory cache hit
            if let cached = PosterImageLoader.shared.cachedImage(
                urlString: video.poster,
                isPrivate: false,
                title: video.title,
                year: video.year
            ) {
                slab.setPosterImage(cached)
                extractAndApplyCinemaColor(
                    from: cached,
                    video: video,
                    slabIndex: index,
                    expectedPreset: expectedPreset,
                    onlyIfMissing: false
                )
                continue
            }

            // Instant high-craft studio placeholder prevents blank rectangles offline
            let placeholder = PosterImageLoader.makeStudioPlaceholder(
                title: video.title,
                subtitle: video.remarks,
                seed: video.id,
                aspectRatio: 2.0 / 3.0,
                includeText: false
            )
            slab.setPosterImage(placeholder)

            extractAndApplyCinemaColor(
                from: placeholder,
                video: video,
                slabIndex: index,
                expectedPreset: expectedPreset,
                onlyIfMissing: true
            )

            // Load crisp 1400px posters into standard card bucket (never polluting .heroUhd)
            if let token = PosterImageLoader.shared.loadImage(
                urlString: video.poster,
                isPrivate: false,
                title: video.title,
                year: video.year,
                preferHighRes: false,
                maxPixelDimension: 1400
            ) { [weak self] loaded in
                guard let self = self,
                      self.activePresetId == expectedPreset,
                      index < self.slabLayers.count,
                      let loaded = loaded
                else { return }
                self.slabLayers[index].setPosterImage(loaded)
                self.extractAndApplyCinemaColor(
                    from: loaded,
                    video: video,
                    slabIndex: index,
                    expectedPreset: expectedPreset,
                    onlyIfMissing: false
                )
            } {
                imageTokens.append(token)
            }
        }
    }

    private func extractAndApplyCinemaColor(
        from image: UIImage,
        video: CmsVideo,
        slabIndex: Int,
        expectedPreset: String,
        onlyIfMissing: Bool
    ) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let cinemaColor = MarcoDominantColorExtractor.extractCinemaBackdropColor(from: image) else {
                return
            }
            DispatchQueue.main.async {
                guard let self = self,
                      self.activePresetId == expectedPreset,
                      slabIndex < self.slabLayers.count
                else { return }
                if onlyIfMissing && self.cinemaColorByVideoId[video.id] != nil {
                    return
                }
                self.cinemaColorByVideoId[video.id] = cinemaColor
                self.slabLayers[slabIndex].updateDominantTint(cinemaColor)

                let lowIdx = Int(floor(max(0, self.scrollPosition)))
                let highIdx = Int(ceil(max(0, self.scrollPosition)))
                if slabIndex == self.focusedIndex || slabIndex == lowIdx || slabIndex == highIdx {
                    self.updateLiveInterpolatedAmbientGlow()
                }
            }
        }
    }

    // MARK: - Focus Sync, Live Radial Glow Blending & Actions

    private func activePresetCinemaAccent() -> UIColor {
        if let tab = studioTabs.first(where: { $0.id == activePresetId }) {
            return MarcoDominantColorExtractor.clampForCinemaBackdrop(Self.color(fromHex: tab.accentHex))
        }
        return MarcoDominantColorExtractor.clampForCinemaBackdrop(UIColor(red: 0.14, green: 0.24, blue: 0.48, alpha: 1.0))
    }

    private func resolvedCinemaColor(at index: Int) -> UIColor {
        guard index >= 0 && index < currentVideos.count else {
            return activePresetCinemaAccent()
        }
        let video = currentVideos[index]
        return cinemaColorByVideoId[video.id] ?? activePresetCinemaAccent()
    }

    private func updateLiveInterpolatedAmbientGlow() {
        ambientGlowView.isHidden = false
        guard !currentVideos.isEmpty else {
            ambientGlowView.setDominantColor(activePresetCinemaAccent(), animated: false)
            return
        }
        let maxIdx = currentVideos.count - 1
        let clampedPos = min(max(scrollPosition, 0), CGFloat(maxIdx))
        let lowIdx = Int(floor(clampedPos))
        let highIdx = min(Int(ceil(clampedPos)), maxIdx)
        let progress = clampedPos - CGFloat(lowIdx)
        let fromColor = resolvedCinemaColor(at: lowIdx)
        let toColor = resolvedCinemaColor(at: highIdx)
        ambientGlowView.setBlendedColor(from: fromColor, to: toColor, progress: progress)
    }

    private func updateFocusedIndexFromScrollPosition(haptic: Bool) {
        guard !currentVideos.isEmpty else { return }
        let nearest = min(max(Int(round(scrollPosition)), 0), currentVideos.count - 1)
        guard nearest != focusedIndex else { return }
        focusedIndex = nearest
        if haptic {
            MarcoHaptics.selection()
        }
        updateFocusHudText()
    }

    private func updateFocusHudText() {
        guard let video = focusedVideo else {
            focusTitleLabel.text = initialTitle ?? "制片厂画廊"
            focusMetaLabel.text = initialSubtitle ?? "经典厂牌 3D 巡礼"
            detailButton.isHidden = true
            return
        }

        focusTitleLabel.text = video.title
        detailButton.isHidden = false

        var parts: [String] = []
        if !video.year.isEmpty {
            parts.append(video.year)
        }
        if let score = video.doubanScore, score > 0 {
            parts.append(String(format: "★ %.1f", score))
        }
        if !video.area.isEmpty {
            parts.append(video.area)
        } else if !video.remarks.isEmpty {
            parts.append(video.remarks)
        }
        focusMetaLabel.text = parts.isEmpty ? "影业典藏" : parts.joined(separator: " · ")
    }

    @objc private func handleBackTapped() {
        MarcoHaptics.light()
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        } else {
            marcoRootCoordinator?.selectSection(.home)
        }
    }

    @objc private func handleOpenFocusedDetail() {
        MarcoHaptics.selection()
        openDetailForFocusedVideo()
    }

    private func openDetailForFocusedVideo() {
        guard let video = focusedVideo else { return }
        let site: CmsSite
        #if DEBUG || targetEnvironment(simulator)
        if store.isSimulatorDemoMode {
            site = SimulatorDemoFixtures.demoSite
        } else {
            site = video.id.hasPrefix("curated:")
                ? CuratedDiscoveryService.curatedSiteSentinel
                : (store.activeSite ?? CuratedDiscoveryService.curatedSiteSentinel)
        }
        #else
        site = video.id.hasPrefix("curated:")
            ? CuratedDiscoveryService.curatedSiteSentinel
            : (store.activeSite ?? CuratedDiscoveryService.curatedSiteSentinel)
        #endif

        let detail = VideoDetailViewController(
            store: store,
            site: site,
            video: video,
            initialSources: [],
            autoResumeHistory: nil
        )
        MarcoZoomTransitionHelper.push(
            detail,
            on: navigationController,
            from: { [weak self] in self?.focusedCardProxyView }
        )
    }

    private static func color(fromHex hex: UInt32) -> UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}
