// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — 3D Ribbon-Helix Studio Gallery Stage (Physical-Thickness Poster Slabs + Continuous Pinch-to-Zoom + 120Hz Inertia)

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

// MARK: - Floating Studio Switcher Glass Pill

private final class StudioSwitcherPillView: UIView, UIPointerInteractionDelegate {
    let presetId: String
    let accentColor: UIColor

    private let glassView = MarcoGlassSurfaceView(style: .capsule, isInteractive: true)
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
        addSubview(glassView)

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
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.78)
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

    func setSelected(_ selected: Bool) {
        isSelectedState = selected
        titleLabel.textColor = selected ? .white : UIColor.white.withAlphaComponent(0.72)
        titleLabel.font = UIFont.systemFont(ofSize: 13, weight: selected ? .bold : .semibold)
        dotView.transform = selected ? CGAffineTransform(scaleX: 1.25, y: 1.25) : .identity
        glassView.contentView.backgroundColor = selected
            ? accentColor.withAlphaComponent(0.28)
            : .clear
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

// MARK: - True 3D Physical-Thickness Poster Slab (CATransformLayer)

/// Sculpted 3D movie poster slab with 7pt physical left/right/bottom thickness planes,
/// dynamic angle-reactive specular sheen, and a recessed volumetric depth shadow plane.
private final class StudioPosterSlab3DLayer: CATransformLayer {
    static let slabThickness: CGFloat = 7.0
    static let cornerRadiusValue: CGFloat = 14.0

    let depthShadowLayer = CALayer()
    let leftEdgeLayer = CALayer()
    let rightEdgeLayer = CALayer()
    let bottomEdgeLayer = CALayer()
    let frontFaceLayer = CALayer()
    let posterContentLayer = CALayer()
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
        let scale = UIScreen.main.scale

        // 1. Recessed volumetric depth shadow plane (z = -8pt)
        depthShadowLayer.backgroundColor = UIColor.black.withAlphaComponent(0.36).cgColor
        depthShadowLayer.cornerRadius = Self.cornerRadiusValue
        depthShadowLayer.cornerCurve = .continuous
        depthShadowLayer.shadowColor = UIColor.black.cgColor
        depthShadowLayer.shadowOpacity = 0.62
        depthShadowLayer.shadowRadius = 18.0
        depthShadowLayer.shadowOffset = CGSize(width: 0, height: 14)
        depthShadowLayer.zPosition = -8.0

        // 2. Physical 7pt 3D thickness edge planes
        leftEdgeLayer.allowsEdgeAntialiasing = true
        leftEdgeLayer.contentsScale = scale
        rightEdgeLayer.allowsEdgeAntialiasing = true
        rightEdgeLayer.contentsScale = scale
        bottomEdgeLayer.allowsEdgeAntialiasing = true
        bottomEdgeLayer.contentsScale = scale

        // 3. Front high-res poster face (z = 0)
        frontFaceLayer.cornerRadius = Self.cornerRadiusValue
        frontFaceLayer.cornerCurve = .continuous
        frontFaceLayer.masksToBounds = true
        frontFaceLayer.allowsEdgeAntialiasing = true
        frontFaceLayer.contentsScale = scale
        frontFaceLayer.borderWidth = 0.75
        frontFaceLayer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
        frontFaceLayer.zPosition = 0.0

        posterContentLayer.contentsGravity = .resizeAspectFill
        posterContentLayer.contentsScale = scale
        posterContentLayer.allowsEdgeAntialiasing = true
        frontFaceLayer.addSublayer(posterContentLayer)

        // Dynamic cinema specular highlight sweeping with 3D yaw & pitch
        specularSheenLayer.type = .axial
        specularSheenLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.white.withAlphaComponent(0.24).cgColor,
            UIColor.white.withAlphaComponent(0.05).cgColor,
            UIColor.clear.cgColor,
        ]
        specularSheenLayer.locations = [0.0, 0.36, 0.56, 1.0]
        specularSheenLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        specularSheenLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        specularSheenLayer.opacity = 0.35
        frontFaceLayer.addSublayer(specularSheenLayer)

        addSublayer(depthShadowLayer)
        addSublayer(leftEdgeLayer)
        addSublayer(rightEdgeLayer)
        addSublayer(bottomEdgeLayer)
        addSublayer(frontFaceLayer)

        updateDominantTint(UIColor(red: 0.24, green: 0.31, blue: 0.44, alpha: 1.0))
        updateGeometry(size: slabSize)
    }

    func updateGeometry(size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        slabSize = size
        let w = size.width
        let h = size.height
        let t = Self.slabThickness
        let edgeInset: CGFloat = 12.0

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        bounds = CGRect(x: 0, y: 0, width: w, height: h)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        let center = CGPoint(x: w * 0.5, y: h * 0.5)

        // Recessed shadow plane
        depthShadowLayer.bounds = CGRect(x: 0, y: 0, width: w - 8, height: h - 8)
        depthShadowLayer.position = center
        depthShadowLayer.zPosition = -8.0
        depthShadowLayer.shadowPath = UIBezierPath(
            roundedRect: depthShadowLayer.bounds,
            cornerRadius: Self.cornerRadiusValue
        ).cgPath

        // Right physical 3D edge (+90° around Y at x = +w/2, z = -t/2)
        rightEdgeLayer.bounds = CGRect(x: 0, y: 0, width: t, height: max(20, h - edgeInset))
        rightEdgeLayer.position = CGPoint(x: w, y: center.y)
        rightEdgeLayer.zPosition = -t * 0.5
        rightEdgeLayer.transform = CATransform3DMakeRotation(.pi * 0.5, 0, 1, 0)

        // Left physical 3D edge (-90° around Y at x = 0, z = -t/2)
        leftEdgeLayer.bounds = CGRect(x: 0, y: 0, width: t, height: max(20, h - edgeInset))
        leftEdgeLayer.position = CGPoint(x: 0, y: center.y)
        leftEdgeLayer.zPosition = -t * 0.5
        leftEdgeLayer.transform = CATransform3DMakeRotation(-.pi * 0.5, 0, 1, 0)

        // Bottom physical 3D edge (+90° around X at y = +h, z = -t/2)
        bottomEdgeLayer.bounds = CGRect(x: 0, y: 0, width: max(20, w - edgeInset), height: t)
        bottomEdgeLayer.position = CGPoint(x: center.x, y: h)
        bottomEdgeLayer.zPosition = -t * 0.5
        bottomEdgeLayer.transform = CATransform3DMakeRotation(.pi * 0.5, 1, 0, 0)

        // Front face
        frontFaceLayer.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        frontFaceLayer.position = center
        posterContentLayer.frame = frontFaceLayer.bounds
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
        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        let resolved: (right: UIColor, left: UIColor, bottom: UIColor)
        if color.getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            let rightColor = UIColor(hue: h, saturation: min(s * 0.90, 0.60), brightness: max(b * 0.56, 0.16), alpha: 1.0)
            let leftColor = UIColor(hue: h, saturation: min(s * 0.88, 0.58), brightness: max(b * 0.64, 0.20), alpha: 1.0)
            let bottomColor = UIColor(hue: h, saturation: min(s * 0.92, 0.62), brightness: max(b * 0.40, 0.12), alpha: 1.0)
            resolved = (rightColor, leftColor, bottomColor)
        } else {
            resolved = (
                UIColor(white: 0.22, alpha: 1.0),
                UIColor(white: 0.26, alpha: 1.0),
                UIColor(white: 0.15, alpha: 1.0)
            )
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rightEdgeLayer.backgroundColor = resolved.right.cgColor
        leftEdgeLayer.backgroundColor = resolved.left.cgColor
        bottomEdgeLayer.backgroundColor = resolved.bottom.cgColor
        CATransaction.commit()
    }

    /// Sweeps specular highlight angle & sheen intensity smoothly with the slab's live 3D orientation.
    func updateSpecular(yaw: CGFloat, pitch: CGFloat, focusWeight: CGFloat) {
        let clampedYaw = min(max(yaw, -1.2), 1.2)
        let clampedPitch = min(max(pitch, 0.0), 1.0)
        let shiftX = 0.5 + clampedYaw * 0.34
        let shiftY = 0.18 + clampedPitch * 0.32
        let yawTerm: CGFloat = abs(clampedYaw) * 0.32
        let pitchTerm: CGFloat = clampedPitch * 0.26
        let focusTerm: CGFloat = focusWeight * 0.14
        let rawOpacity: CGFloat = 0.14 + yawTerm + pitchTerm + focusTerm
        let sheenOpacity = Float(min(max(rawOpacity, 0.12), 0.72))

        specularSheenLayer.startPoint = CGPoint(x: max(0.0, shiftX - 0.55), y: max(0.0, shiftY - 0.35))
        specularSheenLayer.endPoint = CGPoint(x: min(1.0, shiftX + 0.55), y: min(1.0, shiftY + 0.65))
        specularSheenLayer.opacity = sheenOpacity
    }
}

// MARK: - Studio Ribbon Helix 3D Showcase View Controller

/// Immersive full-bleed 3D Ribbon-Helix showcase for studio filmographies (Marvel / Disney / DC / Critics):
/// - True `CATransformLayer` perspective stage (`m34 = -1 / 700`) with 7pt physical-thickness poster slabs
/// - Continuous two-finger pinch-to-zoom (`zoomLevel` in `0.0...1.0`) smoothly unfurling a sculpted tilted
///   helical ribbon into an upright gallery with `+58pt` center focus elevation
/// - Single-finger pan with 120Hz inertial physics & magnetic snap (cooperating with left-edge interactive pop)
/// - On-demand 120Hz `CADisplayLink` that pauses automatically at rest (zero idle CPU/GPU overhead)
public final class StudioRibbonHelixViewController: UIViewController, UIGestureRecognizerDelegate {
    private struct StudioPresetTab {
        let id: String
        let title: String
        let accentHex: UInt32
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
    private var dominantColorByVideoId: [String: UIColor] = [:]
    private var imageTokens: [PosterImageLoadToken] = []
    private var liveRefreshTask: Task<Void, Never>?

    // MARK: - 3D Stage & Physics State

    private let ambientGlowView = AmbientGlowView()
    private let stageView = UIView()
    private let helixTransformLayer = CATransformLayer()
    private let focusedCardProxyView = UIView()
    private var slabLayers: [StudioPosterSlab3DLayer] = []
    private var projectedCenters: [CGPoint] = []
    private var cardSize: CGSize = CGSize(width: 176, height: 260)

    private var zoomLevel: CGFloat = 0.38
    private var targetZoomLevel: CGFloat?
    private var pinchStartZoomLevel: CGFloat = 0.38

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

    // MARK: - QA Accessors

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
        view.backgroundColor = MarcoColors.canvasBackground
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
        updateFocusedCardAmbientGlow(animated: false)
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
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            updateTopFeatherColors()
        }
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updateStagePerspectiveAndCardMetrics()
            layoutHelixSlabs()
        }
    }

    // MARK: - Hierarchy Setup

    private func setupHierarchy() {
        // Layer 0: Full-bleed AmbientGlowView dynamically tinted by focused movie poster
        ambientGlowView.translatesAutoresizingMaskIntoConstraints = false
        ambientGlowView.intensityMultiplier = 1.15
        view.addSubview(ambientGlowView)

        // Layer 1: Full-bleed 3D perspective stage
        stageView.translatesAutoresizingMaskIntoConstraints = false
        stageView.backgroundColor = .clear
        stageView.clipsToBounds = false
        stageView.accessibilityIdentifier = "marco.studio_helix.stage"
        view.addSubview(stageView)

        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 700.0
        helixTransformLayer.sublayerTransform = perspective
        stageView.layer.addSublayer(helixTransformLayer)

        // Invisible frame proxy matching focused 3D card for MarcoZoomTransitionHelper
        focusedCardProxyView.backgroundColor = .clear
        focusedCardProxyView.isUserInteractionEnabled = false
        focusedCardProxyView.layer.cornerRadius = StudioPosterSlab3DLayer.cornerRadiusValue
        focusedCardProxyView.layer.cornerCurve = .continuous
        stageView.addSubview(focusedCardProxyView)

        // Layer 2: Borderless subtle top-edge feather (NO solid bar, NO blur bar, NO hairline)
        topFeatherView.translatesAutoresizingMaskIntoConstraints = false
        topFeatherView.backgroundColor = .clear
        topFeatherView.isUserInteractionEnabled = false
        topFeatherLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        topFeatherLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        topFeatherLayer.locations = [0.0, 0.55, 1.0]
        topFeatherView.layer.addSublayer(topFeatherLayer)
        view.addSubview(topFeatherView)
        updateTopFeatherColors()

        // Layer 3: Floating Top Chrome (Liquid Glass Back Button + Studio Switcher Capsules)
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
        hintIconView.tintColor = UIColor.white.withAlphaComponent(0.86)
        hintIconView.contentMode = .scaleAspectFit

        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        hintLabel.text = "双指捏合舒展 · 单指滑行"
        hintLabel.font = UIFont.systemFont(ofSize: 11.5, weight: .medium)
        hintLabel.textColor = UIColor.white.withAlphaComponent(0.86)

        hintStack.addArrangedSubview(hintIconView)
        hintStack.addArrangedSubview(hintLabel)

        focusTitleLabel.font = UIFont.systemFont(ofSize: 22, weight: .bold)
        focusTitleLabel.textColor = .white
        focusTitleLabel.textAlignment = .center
        focusTitleLabel.numberOfLines = 2
        focusTitleLabel.lineBreakMode = .byTruncatingTail
        focusTitleLabel.layer.shadowColor = UIColor.black.cgColor
        focusTitleLabel.layer.shadowOpacity = 0.55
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

            topChromeBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            topChromeBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            topChromeBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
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

            focusInfoContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            focusInfoContainer.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            focusInfoContainer.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),
            focusInfoContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 460),
            focusInfoContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
        ])
    }

    private func updateTopFeatherColors() {
        let bg = MarcoColors.canvasBackground.resolvedColor(with: traitCollection)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topFeatherLayer.colors = [
            bg.withAlphaComponent(0.78).cgColor,
            bg.withAlphaComponent(0.36).cgColor,
            bg.withAlphaComponent(0.0).cgColor,
        ]
        CATransaction.commit()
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
        let w: CGFloat = isRegular
            ? min(max(floor(bounds.width * 0.24), 196), 248)
            : min(max(floor(bounds.width * 0.44), 152), 192)
        let h: CGFloat = round(w * 1.48)
        let nextSize = CGSize(width: w, height: h)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        helixTransformLayer.frame = bounds
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 700.0
        helixTransformLayer.sublayerTransform = perspective
        CATransaction.commit()

        if abs(nextSize.width - cardSize.width) > 0.5 || abs(nextSize.height - cardSize.height) > 0.5 {
            cardSize = nextSize
            for slab in slabLayers {
                slab.updateGeometry(size: cardSize)
            }
        }
    }

    // MARK: - Gestures (Cooperating with Left-Edge Interactive Pop)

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
        let spacingScale = max(cardSize.width * (0.52 + 0.58 * zoomLevel), 88.0)

        switch gesture.state {
        case .began:
            isPanning = true
            scrollVelocity = 0
            targetSnapIndex = nil
            pauseDisplayLink()

        case .changed:
            let translation = gesture.translation(in: stageView)
            gesture.setTranslation(.zero, in: stageView)
            let diagonalBoost = translation.y * 0.22 * (1.0 - zoomLevel)
            let deltaCards = -(translation.x - diagonalBoost) / spacingScale
            var next = scrollPosition + deltaCards
            if next < 0 {
                next = next * 0.35
            } else if next > maxIndex {
                next = maxIndex + (next - maxIndex) * 0.35
            }
            scrollPosition = next
            updateFocusedIndexFromScrollPosition(haptic: true)
            layoutHelixSlabs()

        case .ended, .cancelled, .failed:
            isPanning = false
            let velocity = gesture.velocity(in: stageView)
            let rawCardVel = -velocity.x / spacingScale
            scrollVelocity = min(max(rawCardVel, -14.0), 14.0)
            if abs(scrollVelocity) < 0.35 {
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
            let delta = CGFloat(log2(Double(scale))) * 0.58
            zoomLevel = min(max(pinchStartZoomLevel + delta, 0.0), 1.0)
            layoutHelixSlabs()

        case .ended, .cancelled, .failed:
            isPinching = false
            if zoomLevel < 0.06 {
                targetZoomLevel = 0.0
                ensureDisplayLinkRunning()
            } else if zoomLevel > 0.94 {
                targetZoomLevel = 1.0
                ensureDisplayLinkRunning()
            }

        default:
            break
        }
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        MarcoHaptics.light()
        let nextTarget: CGFloat = (zoomLevel < 0.55) ? 0.95 : 0.15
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
        var bestDist = CGFloat.greatestFiniteMagnitude
        let hitRadius = max(cardSize.width * 0.68, 92.0)

        for idx in 0..<min(projectedCenters.count, currentVideos.count) {
            let rel = abs(CGFloat(idx) - scrollPosition)
            guard rel <= 5.5 else { continue }
            let center = projectedCenters[idx]
            let dist = hypot(tapPoint.x - center.x, tapPoint.y - center.y)
            // Prefer closer depth cards slightly when overlapping in ribbon mode
            let depthAdjusted = dist + rel * 10.0
            if dist <= hitRadius && depthAdjusted < bestDist {
                bestDist = depthAdjusted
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
        layoutHelixSlabs()

        let scrollSettled = !isPanning && targetSnapIndex == nil && abs(scrollVelocity) < 0.005
        let zoomSettled = !isPinching && targetZoomLevel == nil
        if scrollSettled && zoomSettled {
            pauseDisplayLink()
        }
    }

    // MARK: - 3D Ribbon-Helix Parametric Layout

    private func layoutHelixSlabs() {
        let bounds = stageView.bounds
        guard bounds.width > 1, bounds.height > 1, !slabLayers.isEmpty else { return }

        let z = min(max(zoomLevel, 0.0), 1.0)
        let cardW = cardSize.width
        let cardH = cardSize.height

        // Center stage slightly above vertical midpoint to leave generous breathing room for bottom HUD
        let stageCenterX = bounds.midX
        let stageCenterY = bounds.midY - (traitCollection.horizontalSizeClass == .regular ? 24.0 : 32.0)

        let dx = cardW * (0.36 + 0.78 * z)
        let pitchMaxRadians: CGFloat = 46.0 * .pi / 180.0
        let pitchX = pitchMaxRadians * (1.0 - z)

        if projectedCenters.count != slabLayers.count {
            projectedCenters = Array(repeating: .zero, count: slabLayers.count)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for (index, slab) in slabLayers.enumerated() {
            let rel = CGFloat(index) - scrollPosition
            let absRel = abs(rel)
            let clampedRel = min(max(rel, -4.5), 4.5)

            // Parametric 3D Ribbon-Helix curve -> unfurls seamlessly into standing horizontal gallery at z == 1.0
            let helixX = rel * dx + sin(clampedRel * 0.55) * (cardW * 0.24) * (1.0 - z)
            let helixY = (-rel * (cardH * 0.135) + (absRel * absRel) * 5.2 - 10.0) * (1.0 - z)

            let focusBell = exp(-rel * rel * 1.45)
            let depthFalloff = 52.0 * (1.0 - z) + 34.0 * z
            let ribbonWaveZ = cos(clampedRel * 0.65) * 18.0 * (1.0 - z)
            let focusForwardZ = focusBell * (58.0 * z)
            let posZ = -absRel * depthFalloff + ribbonWaveZ + focusForwardZ

            // Helical yaw & roll flatten smoothly to 0° upright at z == 1.0
            let yawY = (-0.28 * clampedRel - 0.14 * sin(clampedRel * 0.70)) * (1.0 - z * 0.80)
            let rollZ = (-0.15 * sin(clampedRel * 0.55) - 0.07) * (1.0 - z)

            let scale = (0.76 + 0.24 * z) * (1.0 + focusBell * (0.10 + 0.08 * z))

            let visibility: Float
            if absRel > 6.5 {
                visibility = 0.0
            } else if absRel > 4.6 {
                visibility = Float(max(0.0, 1.0 - (absRel - 4.6) / 1.9))
            } else {
                visibility = 1.0
            }

            slab.position = CGPoint(x: stageCenterX, y: stageCenterY)
            slab.isHidden = (visibility <= 0.01)
            slab.opacity = visibility

            if !slab.isHidden {
                var transform = CATransform3DIdentity
                transform = CATransform3DTranslate(transform, helixX, helixY, posZ)
                transform = CATransform3DRotate(transform, yawY, 0, 1, 0)
                transform = CATransform3DRotate(transform, pitchX, 1, 0, 0)
                transform = CATransform3DRotate(transform, rollZ, 0, 0, 1)
                transform = CATransform3DScale(transform, scale, scale, 1.0)
                slab.transform = transform
                slab.zPosition = posZ
                slab.updateSpecular(yaw: yawY, pitch: pitchX, focusWeight: focusBell)
            }

            // Approximate perspective-projected 2D center for crisp tap hit-testing
            let perspFactor = 700.0 / max(700.0 - posZ, 120.0)
            let projX = stageCenterX + helixX * perspFactor
            let projY = stageCenterY + helixY * perspFactor
            projectedCenters[index] = CGPoint(x: projX, y: projY)

            if index == focusedIndex {
                let proxyW = cardW * scale * perspFactor
                let proxyH = cardH * scale * perspFactor
                focusedCardProxyView.frame = CGRect(
                    x: projX - proxyW * 0.5,
                    y: projY - proxyH * 0.5,
                    width: proxyW,
                    height: proxyH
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
        updateFocusedCardAmbientGlow(animated: animated)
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

        for (index, video) in currentVideos.enumerated() {
            let slab = StudioPosterSlab3DLayer()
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
                extractAndApplyDominantColor(
                    from: cached,
                    video: video,
                    slabIndex: index,
                    expectedPreset: expectedPreset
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

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let dom = MarcoDominantColorExtractor.extractDominantColor(from: placeholder) else { return }
                DispatchQueue.main.async {
                    guard let self = self,
                          self.activePresetId == expectedPreset,
                          index < self.slabLayers.count,
                          self.dominantColorByVideoId[video.id] == nil
                    else { return }
                    self.dominantColorByVideoId[video.id] = dom
                    self.slabLayers[index].updateDominantTint(dom)
                    if index == self.focusedIndex {
                        self.ambientGlowView.setDominantColor(dom, animated: true)
                    }
                }
            }

            if let token = PosterImageLoader.shared.loadImage(
                urlString: video.poster,
                isPrivate: false,
                title: video.title,
                year: video.year,
                preferHighRes: true,
                maxPixelDimension: 720
            ) { [weak self] loaded in
                guard let self = self,
                      self.activePresetId == expectedPreset,
                      index < self.slabLayers.count,
                      let loaded = loaded
                else { return }
                self.slabLayers[index].setPosterImage(loaded)
                self.extractAndApplyDominantColor(
                    from: loaded,
                    video: video,
                    slabIndex: index,
                    expectedPreset: expectedPreset
                )
            } {
                imageTokens.append(token)
            }
        }
    }

    private func extractAndApplyDominantColor(
        from image: UIImage,
        video: CmsVideo,
        slabIndex: Int,
        expectedPreset: String
    ) {
        PosterImageLoader.shared.dominantColor(
            for: image,
            urlString: video.poster,
            isPrivate: false
        ) { [weak self] dom in
            guard let self = self,
                  self.activePresetId == expectedPreset,
                  slabIndex < self.slabLayers.count,
                  let dom = dom
            else { return }
            self.dominantColorByVideoId[video.id] = dom
            self.slabLayers[slabIndex].updateDominantTint(dom)
            if slabIndex == self.focusedIndex {
                self.ambientGlowView.setDominantColor(dom, animated: true)
            }
        }
    }

    // MARK: - Focus Sync & Actions

    private func updateFocusedIndexFromScrollPosition(haptic: Bool) {
        guard !currentVideos.isEmpty else { return }
        let nearest = min(max(Int(round(scrollPosition)), 0), currentVideos.count - 1)
        guard nearest != focusedIndex else { return }
        focusedIndex = nearest
        if haptic {
            MarcoHaptics.selection()
        }
        updateFocusHudText()
        updateFocusedCardAmbientGlow(animated: true)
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

    private func updateFocusedCardAmbientGlow(animated: Bool) {
        guard store.storage.preferences().ambientGlowEnabled else {
            ambientGlowView.isHidden = true
            return
        }
        ambientGlowView.isHidden = false

        if let video = focusedVideo, let dom = dominantColorByVideoId[video.id] {
            ambientGlowView.setDominantColor(dom, animated: animated)
        } else if let tab = studioTabs.first(where: { $0.id == activePresetId }) {
            ambientGlowView.setDominantColor(Self.color(fromHex: tab.accentHex), animated: animated)
        } else {
            ambientGlowView.resetToDefault(animated: animated)
        }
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
