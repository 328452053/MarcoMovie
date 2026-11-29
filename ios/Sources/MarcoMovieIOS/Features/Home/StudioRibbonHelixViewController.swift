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

// MARK: - Floating Studio Switcher Glass Pill (Pure Clipped Capsule Highlight)

private final class StudioSwitcherPillView: UIView, UIPointerInteractionDelegate {
    let presetId: String
    let accentColor: UIColor

    private let glassView = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let capsuleFillView = UIView()
    private let stack = UIStackView()
    private let dotView = UIView()
    private let titleLabel = UILabel()
    private var isSelectedState: Bool = false

    var onTap: (() -> Void)?

    init(presetId: String, title: String, accentColor: UIColor) {
        self.presetId = presetId
        self.accentColor = accentColor
        super.init(frame: .zero)
        setup(title: title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(title: String) {
        backgroundColor = .clear
        isOpaque = false

        glassView.translatesAutoresizingMaskIntoConstraints = false
        glassView.contentView.backgroundColor = .clear
        addSubview(glassView)

        // Pure clipped capsule highlight pill inside glassView.contentView (zero square box)
        capsuleFillView.translatesAutoresizingMaskIntoConstraints = false
        capsuleFillView.isUserInteractionEnabled = false
        capsuleFillView.clipsToBounds = true
        capsuleFillView.layer.cornerCurve = .continuous
        capsuleFillView.backgroundColor = .clear
        capsuleFillView.alpha = 0.0
        glassView.contentView.addSubview(capsuleFillView)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        glassView.contentView.addSubview(stack)

        dotView.translatesAutoresizingMaskIntoConstraints = false
        dotView.backgroundColor = accentColor
        dotView.layer.cornerRadius = 3.5
        dotView.clipsToBounds = true

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = title
        titleLabel.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.76)
        titleLabel.numberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        stack.addArrangedSubview(dotView)
        stack.addArrangedSubview(titleLabel)

        NSLayoutConstraint.activate([
            glassView.topAnchor.constraint(equalTo: topAnchor),
            glassView.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassView.trailingAnchor.constraint(equalTo: trailingAnchor),
            glassView.bottomAnchor.constraint(equalTo: bottomAnchor),
            glassView.heightAnchor.constraint(equalToConstant: 36),

            capsuleFillView.topAnchor.constraint(equalTo: glassView.contentView.topAnchor),
            capsuleFillView.leadingAnchor.constraint(equalTo: glassView.contentView.leadingAnchor),
            capsuleFillView.trailingAnchor.constraint(equalTo: glassView.contentView.trailingAnchor),
            capsuleFillView.bottomAnchor.constraint(equalTo: glassView.contentView.bottomAnchor),

            dotView.widthAnchor.constraint(equalToConstant: 7),
            dotView.heightAnchor.constraint(equalToConstant: 7),

            stack.topAnchor.constraint(equalTo: glassView.contentView.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: glassView.contentView.bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: glassView.contentView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: glassView.contentView.trailingAnchor, constant: -13),
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
        addInteraction(UIPointerInteraction(delegate: self))
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let radius = capsuleFillView.bounds.height * 0.5
        capsuleFillView.layer.cornerRadius = radius
        capsuleFillView.layer.cornerCurve = .continuous
    }

    func setSelected(_ selected: Bool) {
        isSelectedState = selected
        let pixelWidth = 1.0 / max(UIScreen.main.scale, 1.0)
        titleLabel.textColor = selected ? .white : UIColor.white.withAlphaComponent(0.76)
        titleLabel.font = UIFont.systemFont(ofSize: 13, weight: selected ? .bold : .semibold)
        dotView.transform = selected ? CGAffineTransform(scaleX: 1.22, y: 1.22) : .identity
        glassView.contentView.backgroundColor = .clear

        if selected {
            capsuleFillView.backgroundColor = accentColor.withAlphaComponent(0.32)
            capsuleFillView.layer.borderWidth = pixelWidth
            capsuleFillView.layer.borderColor = accentColor.withAlphaComponent(0.62).cgColor
            capsuleFillView.alpha = 1.0
        } else {
            capsuleFillView.backgroundColor = .clear
            capsuleFillView.layer.borderWidth = 0
            capsuleFillView.layer.borderColor = nil
            capsuleFillView.alpha = 0.0
        }

        accessibilityTraits = selected ? [.button, .selected] : .button
    }

    @objc private func handleTap() {
        MarcoHaptics.selection()
        onTap?()
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        UIPointerStyle(effect: .lift(UITargetedPreview(view: glassView)))
    }
}

// MARK: - Premium Native 3D Poster Card Slab (Continuous-Corner Backplate + Bevel + Specular Sheen)

/// Sculpted V4 3D movie poster slab engineered for artifact-free perspective rotations:
/// - Soft recessed `depthShadowLayer` (`z = -7.0`, continuous `16pt` radius)
/// - Matched continuous-corner metallic dark `backplateLayer` (`z = -2.5`, continuous `16pt` radius)
/// - High-res `frontFaceLayer` (`z = 0`, continuous `16pt` radius, `1px` specular bevel highlight border)
/// - Angle-reactive `specularSheenLayer` sweeping across the poster face with live 3D yaw, pitch & focus
private final class StudioPosterSlab3DLayer: CATransformLayer {
    static let cornerRadiusValue: CGFloat = 16.0

    let depthShadowLayer = CALayer()
    let backplateLayer = CAGradientLayer()
    let frontFaceLayer = CALayer()
    let posterContentLayer = CALayer()
    let bevelSheenLayer = CAGradientLayer()
    let specularSheenLayer = CAGradientLayer()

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
        let accentHex: UInt32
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
    }

    private struct ProjectedCardMetrics {
        let center: CGPoint
        let size: CGSize
        let posZ: CGFloat
    }

    private static let defaultStudioTabs: [StudioPresetTab] = [
        StudioPresetTab(id: "marvel", title: "漫威宇宙", accentHex: 0xE62429),
        StudioPresetTab(id: "disney", title: "迪士尼动画", accentHex: 0x1D6BFF),
        StudioPresetTab(id: "dc", title: "DC 电影宇宙", accentHex: 0x0476F2),
        StudioPresetTab(id: "douban_top", title: "口碑严选", accentHex: 0x00B51D),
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

    // MARK: - Floating Chrome & Bottom Focus HUD

    private let topFeatherView = UIView()
    private let topFeatherLayer = CAGradientLayer()
    private let topChromeBar = UIView()
    private let backGlassButton = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
    private let backIconView = UIImageView()
    private let studioScrollView = UIScrollView()
    private let studioPillsStack = UIStackView()
    private var studioPillViews: [StudioSwitcherPillView] = []

    private let focusInfoContainer = UIStackView()
    private let hintPill = MarcoGlassSurfaceView(style: .capsule, isInteractive: false)
    private let hintStack = UIStackView()
    private let hintIconView = UIImageView()
    private let hintLabel = UILabel()
    private let focusTitleLabel = UILabel()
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

    // MARK: - QA Accessors (Existing + V4)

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
            let hex = matchedSpec?.accentHex ?? 0x0A84FF
            tabs.insert(StudioPresetTab(id: activePresetId, title: tabTitle, accentHex: hex), at: 0)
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
        updateTopFeatherFrame()
        updateStagePerspectiveAndCardMetrics()
        layoutHelixSlabs()
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateStagePerspectiveAndCardMetrics()
            layoutHelixSlabs()
        }
    }

    // MARK: - Hierarchy Setup

    private func setupHierarchy() {
        // Layer 0: Unconditional full-bleed radial dark cinema backdrop
        ambientGlowView.translatesAutoresizingMaskIntoConstraints = false
        ambientGlowView.isHidden = false
        ambientGlowView.configureStudioRadialBackdrop(animated: false)
        view.addSubview(ambientGlowView)

        // Layer 1: Full-bleed 3D perspective stage
        stageView.translatesAutoresizingMaskIntoConstraints = false
        stageView.backgroundColor = .clear
        stageView.clipsToBounds = false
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

        // Layer 2: Borderless subtle dark cinema top-edge feather (no blur bar / hairline)
        topFeatherView.translatesAutoresizingMaskIntoConstraints = false
        topFeatherView.backgroundColor = .clear
        topFeatherView.isUserInteractionEnabled = false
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

        // Layer 3: Floating Top Chrome (Safe-Area Bound Back Button + Studio Switcher Capsules)
        topChromeBar.translatesAutoresizingMaskIntoConstraints = false
        topChromeBar.backgroundColor = .clear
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

        studioScrollView.translatesAutoresizingMaskIntoConstraints = false
        studioScrollView.showsHorizontalScrollIndicator = false
        studioScrollView.showsVerticalScrollIndicator = false
        studioScrollView.alwaysBounceHorizontal = true
        studioScrollView.clipsToBounds = false
        topChromeBar.addSubview(studioScrollView)

        studioPillsStack.translatesAutoresizingMaskIntoConstraints = false
        studioPillsStack.axis = .horizontal
        studioPillsStack.spacing = 8
        studioPillsStack.alignment = .center
        studioScrollView.addSubview(studioPillsStack)

        for tab in studioTabs {
            let pill = StudioSwitcherPillView(
                presetId: tab.id,
                title: tab.title,
                accentColor: Self.color(fromHex: tab.accentHex)
            )
            pill.onTap = { [weak self] in
                self?.switchStudio(to: tab.id)
            }
            studioPillViews.append(pill)
            studioPillsStack.addArrangedSubview(pill)
        }

        // Layer 4: Bottom Focus HUD (Hint Pill + Title + Metadata + Quick Detail CTA)
        focusInfoContainer.translatesAutoresizingMaskIntoConstraints = false
        focusInfoContainer.axis = .vertical
        focusInfoContainer.alignment = .center
        focusInfoContainer.spacing = 8
        view.addSubview(focusInfoContainer)

        hintPill.translatesAutoresizingMaskIntoConstraints = false
        hintPill.isUserInteractionEnabled = false

        hintStack.translatesAutoresizingMaskIntoConstraints = false
        hintStack.axis = .horizontal
        hintStack.spacing = 5
        hintStack.alignment = .center
        hintPill.contentView.addSubview(hintStack)

        hintIconView.translatesAutoresizingMaskIntoConstraints = false
        hintIconView.image = MarcoSymbols.image("sparkles", pointSize: 11, weight: .semibold)?
            .withRenderingMode(.alwaysTemplate)
        hintIconView.tintColor = UIColor.white.withAlphaComponent(0.88)
        hintIconView.contentMode = .scaleAspectFit

        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        hintLabel.text = "双指捏合缩放 · 上下滑动旋展"
        hintLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .medium)
        hintLabel.textColor = UIColor.white.withAlphaComponent(0.88)

        hintStack.addArrangedSubview(hintIconView)
        hintStack.addArrangedSubview(hintLabel)

        focusTitleLabel.font = UIFont.systemFont(ofSize: 22, weight: .bold)
        focusTitleLabel.textColor = .white
        focusTitleLabel.textAlignment = .center
        focusTitleLabel.numberOfLines = 2
        focusTitleLabel.lineBreakMode = .byTruncatingTail
        focusTitleLabel.layer.shadowColor = UIColor.black.cgColor
        focusTitleLabel.layer.shadowOpacity = 0.62
        focusTitleLabel.layer.shadowOffset = CGSize(width: 0, height: 2)
        focusTitleLabel.layer.shadowRadius = 10
        focusTitleLabel.accessibilityIdentifier = "marco.studio_helix.focus_title"

        focusMetaLabel.font = MarcoTypography.monospacedDigits(size: 13, weight: .medium, textStyle: .footnote)
        focusMetaLabel.textColor = UIColor.white.withAlphaComponent(0.84)
        focusMetaLabel.textAlignment = .center
        focusMetaLabel.numberOfLines = 1

        detailButton.addTarget(self, action: #selector(handleOpenFocusedDetail), for: .touchUpInside)
        detailButton.accessibilityIdentifier = "marco.studio_helix.detail_button"

        focusInfoContainer.addArrangedSubview(hintPill)
        focusInfoContainer.addArrangedSubview(focusTitleLabel)
        focusInfoContainer.addArrangedSubview(focusMetaLabel)
        focusInfoContainer.addArrangedSubview(detailButton)
        focusInfoContainer.setCustomSpacing(12, after: focusMetaLabel)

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
            topFeatherView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 88),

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

            studioScrollView.leadingAnchor.constraint(equalTo: backGlassButton.trailingAnchor, constant: 12),
            studioScrollView.trailingAnchor.constraint(equalTo: topChromeBar.trailingAnchor),
            studioScrollView.topAnchor.constraint(equalTo: topChromeBar.topAnchor),
            studioScrollView.bottomAnchor.constraint(equalTo: topChromeBar.bottomAnchor),

            studioPillsStack.topAnchor.constraint(equalTo: studioScrollView.contentLayoutGuide.topAnchor, constant: 4),
            studioPillsStack.bottomAnchor.constraint(equalTo: studioScrollView.contentLayoutGuide.bottomAnchor, constant: -4),
            studioPillsStack.leadingAnchor.constraint(equalTo: studioScrollView.contentLayoutGuide.leadingAnchor),
            studioPillsStack.trailingAnchor.constraint(equalTo: studioScrollView.contentLayoutGuide.trailingAnchor, constant: 8),
            studioPillsStack.heightAnchor.constraint(equalToConstant: 36),

            hintIconView.widthAnchor.constraint(equalToConstant: 12),
            hintIconView.heightAnchor.constraint(equalToConstant: 12),

            hintStack.topAnchor.constraint(equalTo: hintPill.contentView.topAnchor, constant: 5),
            hintStack.bottomAnchor.constraint(equalTo: hintPill.contentView.bottomAnchor, constant: -5),
            hintStack.leadingAnchor.constraint(equalTo: hintPill.contentView.leadingAnchor, constant: 11),
            hintStack.trailingAnchor.constraint(equalTo: hintPill.contentView.trailingAnchor, constant: -12),

            focusInfoContainer.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            focusInfoContainer.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            focusInfoContainer.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            focusInfoContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            focusInfoContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
        ])
    }

    private func updateTopFeatherFrame() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topFeatherLayer.frame = topFeatherView.bounds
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

    // MARK: - Gestures (Vertical/Diagonal Pan + Pinch + Left-Edge Interactive Pop Cooperation)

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
        stageView.addGestureRecognizer(doubleTapGesture)

        singleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTapGesture.numberOfTapsRequired = 1
        singleTapGesture.require(toFail: doubleTapGesture)
        stageView.addGestureRecognizer(singleTapGesture)
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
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

        return HelixCardPose(
            helixX: helixX,
            helixY: helixY,
            posZ: posZ,
            rotateX: rotateX,
            rotateY: rotateY,
            rotateZ: rotateZ,
            scale: scale,
            focusBell: focusBell,
            visibility: visibility
        )
    }

    private func layoutHelixSlabs() {
        let bounds = stageView.bounds
        guard bounds.width > 1, bounds.height > 1, !slabLayers.isEmpty else { return }

        let z = min(max(zoomLevel, 0.0), 1.0)
        let cardW = cardSize.width
        let cardH = cardSize.height

        // Center stage slightly above vertical midpoint to leave generous breathing room for bottom Focus HUD
        let stageCenterX = bounds.midX
        let stageCenterY = bounds.midY - (traitCollection.horizontalSizeClass == .regular ? 24.0 : 36.0)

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

            slab.position = CGPoint(x: stageCenterX, y: stageCenterY)
            // Keep slab.zPosition == 0 so CATransform3DTranslate carries true Z without double-applying depth!
            slab.zPosition = 0
            slab.isHidden = (pose.visibility <= 0.01)
            slab.setSlabOpacity(pose.visibility)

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

            // Perspective-projected 2D center & frame for accurate tap hit-testing and zoom transition proxy
            let perspFactor = Self.perspectiveDistance / max(Self.perspectiveDistance - pose.posZ, 160.0)
            let projX = stageCenterX + pose.helixX * perspFactor
            let projY = stageCenterY + pose.helixY * perspFactor
            let projW = cardW * pose.scale * perspFactor
            let projH = cardH * pose.scale * perspFactor
            projectedMetrics[index] = ProjectedCardMetrics(
                center: CGPoint(x: projX, y: projY),
                size: CGSize(width: projW, height: projH),
                posZ: pose.posZ
            )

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
        for pill in studioPillViews {
            pill.setSelected(pill.presetId == presetId)
        }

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
