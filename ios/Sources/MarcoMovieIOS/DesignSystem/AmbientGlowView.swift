// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Marco Movie iOS — Cover-Art Dominant Color Extraction, Subtle Ambient Mesh Glow & Layer-0 Rex Atmosphere

import UIKit

// MARK: - Dominant Color Extractor

public enum MarcoDominantColorExtractor {
    /// Extracts a tasteful, low-saturation Apple Music / Apple TV+ ambient color from any `UIImage`
    /// by downsampling to a 24x24 RGBA8 bitmap, ignoring pure black/white, and clamping vibrancy.
    public static func extractDominantColor(from image: UIImage) -> UIColor? {
        guard let cgImage = image.cgImage else { return nil }
        let dimension = 24
        let bytesPerPixel = 4
        let bytesPerRow = dimension * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: dimension * dimension * bytesPerPixel)

        guard let context = CGContext(
            data: &pixels,
            width: dimension,
            height: dimension,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return nil
        }

        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: dimension, height: dimension))

        let bucketCount = 18
        var bucketScore = [CGFloat](repeating: 0, count: bucketCount)
        var bucketR = [CGFloat](repeating: 0, count: bucketCount)
        var bucketG = [CGFloat](repeating: 0, count: bucketCount)
        var bucketB = [CGFloat](repeating: 0, count: bucketCount)

        var fallbackR: CGFloat = 0
        var fallbackG: CGFloat = 0
        var fallbackB: CGFloat = 0
        var fallbackWeight: CGFloat = 0

        for idx in stride(from: 0, to: pixels.count, by: 4) {
            let a = CGFloat(pixels[idx + 3]) / 255.0
            if a < 0.5 { continue }

            // Un-premultiply safely.
            let r = min(CGFloat(pixels[idx]) / (255.0 * a), 1.0)
            let g = min(CGFloat(pixels[idx + 1]) / (255.0 * a), 1.0)
            let b = min(CGFloat(pixels[idx + 2]) / (255.0 * a), 1.0)

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let delta = maxC - minC
            let brightness = maxC
            let saturation = maxC > 0.0001 ? (delta / maxC) : 0

            // Ignore pure black and washed-out pure white pixels.
            if brightness < 0.12 { continue }
            if brightness > 0.94 && saturation < 0.12 { continue }

            let baseWeight = 0.25 + brightness * 0.75
            fallbackR += r * baseWeight
            fallbackG += g * baseWeight
            fallbackB += b * baseWeight
            fallbackWeight += baseWeight

            // Near-achromatic pixels contribute to fallback only, not chromatic hue buckets.
            if saturation < 0.14 { continue }

            var hue: CGFloat = 0
            if delta > 0.0001 {
                if maxC == r {
                    hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
                } else if maxC == g {
                    hue = ((b - r) / delta) + 2.0
                } else {
                    hue = ((r - g) / delta) + 4.0
                }
                hue /= 6.0
                if hue < 0 { hue += 1.0 }
            }

            let bucketIndex = min(Int(hue * CGFloat(bucketCount)), bucketCount - 1)
            let midToneBonus = 1.0 - abs(brightness - 0.55)
            let weight = (0.35 + saturation * 1.15) * max(midToneBonus, 0.25)
            bucketScore[bucketIndex] += weight
            bucketR[bucketIndex] += r * weight
            bucketG[bucketIndex] += g * weight
            bucketB[bucketIndex] += b * weight
        }

        var bestBucket = -1
        var bestScore: CGFloat = 0
        for i in 0..<bucketCount where bucketScore[i] > bestScore {
            bestScore = bucketScore[i]
            bestBucket = i
        }

        let rawColor: UIColor
        if bestBucket >= 0 && bestScore > 0.001 {
            rawColor = UIColor(
                red: bucketR[bestBucket] / bestScore,
                green: bucketG[bestBucket] / bestScore,
                blue: bucketB[bestBucket] / bestScore,
                alpha: 1.0
            )
        } else if fallbackWeight > 0.001 {
            rawColor = UIColor(
                red: fallbackR / fallbackWeight,
                green: fallbackG / fallbackWeight,
                blue: fallbackB / fallbackWeight,
                alpha: 1.0
            )
        } else {
            return nil
        }

        return clampForAmbientWarmth(rawColor)
    }

    /// Clamps saturation and brightness into a serene, low-saturation Apple ambient range.
    public static func clampForAmbientWarmth(_ color: UIColor) -> UIColor {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        guard color.getHue(&h, saturation: &s, brightness: &b, alpha: &a) else {
            return color
        }
        let clampedSaturation = min(max(s * 0.72, 0.16), 0.46)
        let clampedBrightness = min(max(b, 0.36), 0.70)
        return UIColor(hue: h, saturation: clampedSaturation, brightness: clampedBrightness, alpha: 1.0)
    }

    /// Derives a harmonious companion tint shifted slightly in hue for organic multi-blob mesh depth.
    public static func companionTint(for primary: UIColor) -> UIColor {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        guard primary.getHue(&h, saturation: &s, brightness: &b, alpha: &a) else {
            return primary
        }
        let shiftedHue = (h + 0.075).truncatingRemainder(dividingBy: 1.0)
        let shiftedSat = min(max(s * 0.85, 0.14), 0.42)
        let shiftedBright = min(max(b * 0.90, 0.30), 0.64)
        return UIColor(hue: shiftedHue, saturation: shiftedSat, brightness: shiftedBright, alpha: 1.0)
    }
}

// MARK: - Ambient Mesh Glow & Layer-0 Continuous Rex Atmosphere View

/// Multi-layer radial ambient wash and Layer-0 continuous Rex full-bleed atmosphere view.
/// When `heroBottomAnchorY > 0`, holds smooth continuous color across the entire hero transition zone
/// (`y = 0...heroHeight + 48pt`) before dissolving via a smooth 7-stop gradient into `MarcoColors.canvasBackground`.
public final class AmbientGlowView: UIView {
    private static let defaultCinemaTint = UIColor(red: 0.24, green: 0.31, blue: 0.44, alpha: 1.0)
    private static let rexSolidPastHero: CGFloat = 48.0

    /// Confirms this view renders a continuous Layer-0 atmospheric wash with zero bottom dissolve seam layer.
    public var hasBottomDissolveSeamLayer: Bool { false }

    private let rexWashLayer = CAGradientLayer()
    private let primaryBlobLayer = CAGradientLayer()
    private let secondaryBlobLayer = CAGradientLayer()
    private let canvasFadeLayer = CAGradientLayer()

    private var currentPrimaryColor: UIColor = AmbientGlowView.defaultCinemaTint
    private var extractionGeneration: UInt64 = 0
    private var rexBaseHeroHeight: CGFloat = 0
    private var rexScrollOffsetY: CGFloat = 0
    private var lastRexBoundsSize: CGSize = .zero

    /// Optional multiplier (`0.0...1.5`) for pages wanting an even subtler wash.
    public var intensityMultiplier: CGFloat = 1.0 {
        didSet {
            if abs(oldValue - intensityMultiplier) > 0.001 {
                applyGradientColors(animated: false)
            }
        }
    }

    /// Backwards-compatible Layer-0 Rex Hero bottom anchor in this view's coordinate space (`0` disables Rex mode).
    /// Prefer `configureRexAtmosphere(heroHeight:animated:)` + `updateRexScrollOffset(_:)` for zero-allocation 120Hz scrolling.
    public var heroBottomAnchorY: CGFloat {
        get {
            guard rexBaseHeroHeight > 0 else { return 0 }
            return max(0, rexBaseHeroHeight - rexScrollOffsetY)
        }
        set {
            if newValue <= 0 {
                if rexBaseHeroHeight > 0 {
                    configureRexAtmosphere(heroHeight: 0, animated: false)
                }
            } else if rexBaseHeroHeight > 0 {
                updateRexScrollOffset(max(0, rexBaseHeroHeight - newValue))
            } else {
                configureRexAtmosphere(heroHeight: newValue, animated: false)
            }
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayers() {
        isUserInteractionEnabled = false
        backgroundColor = .clear
        clipsToBounds = true

        rexWashLayer.type = .axial
        rexWashLayer.anchorPoint = .zero
        rexWashLayer.position = .zero
        rexWashLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        rexWashLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        rexWashLayer.isHidden = true

        primaryBlobLayer.type = .radial
        primaryBlobLayer.startPoint = CGPoint(x: 0.28, y: 0.08)
        primaryBlobLayer.endPoint = CGPoint(x: 1.05, y: 0.92)
        primaryBlobLayer.locations = [0.0, 0.48, 1.0]

        secondaryBlobLayer.type = .radial
        secondaryBlobLayer.startPoint = CGPoint(x: 0.82, y: 0.14)
        secondaryBlobLayer.endPoint = CGPoint(x: 0.08, y: 0.96)
        secondaryBlobLayer.locations = [0.0, 0.52, 1.0]

        canvasFadeLayer.type = .axial
        canvasFadeLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        canvasFadeLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        canvasFadeLayer.locations = [0.0, 0.58, 1.0]

        layer.addSublayer(rexWashLayer)
        layer.addSublayer(primaryBlobLayer)
        layer.addSublayer(secondaryBlobLayer)
        layer.addSublayer(canvasFadeLayer)

        applyGradientColors(animated: false)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        primaryBlobLayer.frame = bounds
        secondaryBlobLayer.frame = bounds
        canvasFadeLayer.frame = bounds
        CATransaction.commit()
        if rexBaseHeroHeight > 0 && bounds.size != lastRexBoundsSize {
            updateRexGeometryAndColors(animated: false)
        }
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            applyGradientColors(animated: false)
        }
    }

    /// Configures Layer-0 continuous Rex full-bleed atmosphere for a given Hero height (`<= 0` restores radial mesh).
    /// Colors and stop locations are baked once here and only regenerated when dominant color, hero height,
    /// intensity multiplier, bounds, or light/dark appearance changes.
    public func configureRexAtmosphere(heroHeight: CGFloat, animated: Bool = false) {
        let clamped = max(0, heroHeight)
        if clamped <= 0 {
            let wasRex = rexBaseHeroHeight > 0 || !rexWashLayer.isHidden
            rexBaseHeroHeight = 0
            rexScrollOffsetY = 0
            lastRexBoundsSize = .zero
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rexWashLayer.transform = CATransform3DIdentity
            CATransaction.commit()
            if wasRex {
                applyGradientColors(animated: animated)
            }
            return
        }

        let needsBake = abs(rexBaseHeroHeight - clamped) > 0.5
            || rexWashLayer.isHidden
            || bounds.size != lastRexBoundsSize
            || animated
        rexBaseHeroHeight = clamped
        if needsBake {
            updateRexGeometryAndColors(animated: animated)
        }
    }

    /// Translates the pre-baked Rex wash layer on the GPU during 120Hz vertical scrolling with zero allocations.
    /// Overscroll (`offsetY < 0`) pins the top of the wash at `y = 0`; scrolling past Hero glides it smoothly off-screen.
    public func updateRexScrollOffset(_ offsetY: CGFloat) {
        guard rexBaseHeroHeight > 0 else { return }
        let clamped = max(0, offsetY)
        guard abs(clamped - rexScrollOffsetY) > 0.25 else { return }
        rexScrollOffsetY = clamped
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rexWashLayer.transform = CATransform3DMakeTranslation(0, -clamped, 0)
        CATransaction.commit()
    }

    /// Sets the dominant color directly and cross-fades the ambient mesh smoothly.
    public func setDominantColor(_ color: UIColor?, animated: Bool = true) {
        extractionGeneration &+= 1
        let target = color.map(MarcoDominantColorExtractor.clampForAmbientWarmth) ?? Self.defaultCinemaTint
        currentPrimaryColor = target
        applyGradientColors(animated: animated)
    }

    /// Linearly blends between two slide dominant colors during live horizontal Hero carousel swipes.
    public func setBlendedColor(from: UIColor, to: UIColor, progress: CGFloat) {
        extractionGeneration &+= 1
        let t = min(max(progress, 0.0), 1.0)
        let blended = Self.interpolateColor(from: from, to: to, progress: t)
        currentPrimaryColor = MarcoDominantColorExtractor.clampForAmbientWarmth(blended)
        applyGradientColors(animated: false)
    }

    /// Extracts the dominant tone off the main thread from cover artwork and cross-fades smoothly.
    public func updateFromImage(_ image: UIImage?, animated: Bool = true) {
        extractionGeneration &+= 1
        let expectedGen = extractionGeneration
        guard let image = image else {
            currentPrimaryColor = Self.defaultCinemaTint
            applyGradientColors(animated: animated)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let extracted = MarcoDominantColorExtractor.extractDominantColor(from: image)
            DispatchQueue.main.async {
                guard let self = self, self.extractionGeneration == expectedGen else { return }
                self.currentPrimaryColor = extracted ?? Self.defaultCinemaTint
                self.applyGradientColors(animated: animated)
            }
        }
    }

    /// Resets back to the calm default cinema slate ambient tint.
    public func resetToDefault(animated: Bool = true) {
        setDominantColor(nil, animated: animated)
    }

    /// Returns the currently active atmospheric edge color (matching `updateRexGeometryAndColors` identically).
    public var currentAtmosphericEdgeColor: UIColor {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let multiplier = min(max(intensityMultiplier, 0.0), 1.5)
        let canvas = MarcoColors.canvasBackground.resolvedColor(with: traitCollection)
        let blendWeight = min(max((isDark ? 0.56 : 0.34) * multiplier, 0.0), 0.85)
        return Self.interpolateColor(from: canvas, to: currentPrimaryColor, progress: blendWeight)
    }

    /// WCAG relative luminance ink-polarity helper (`true` -> use crisp white ink; `false` -> use dark ink).
    public static func shouldUseLightForeground(over color: UIColor) -> Bool {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if !color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            var white: CGFloat = 0
            if color.getWhite(&white, alpha: &a) {
                r = white
                g = white
                b = white
            }
        }
        func linearize(_ c: CGFloat) -> CGFloat {
            let clamped = min(max(c, 0), 1)
            return clamped <= 0.03928 ? (clamped / 12.92) : pow((clamped + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
        return luminance < 0.42
    }

    private static func interpolateColor(from: UIColor, to: UIColor, progress: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 1
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 1
        if !from.getRed(&r1, green: &g1, blue: &b1, alpha: &a1) {
            var w: CGFloat = 0
            if from.getWhite(&w, alpha: &a1) { r1 = w; g1 = w; b1 = w }
        }
        if !to.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) {
            var w: CGFloat = 0
            if to.getWhite(&w, alpha: &a2) { r2 = w; g2 = w; b2 = w }
        }
        return UIColor(
            red: r1 + (r2 - r1) * progress,
            green: g1 + (g2 - g1) * progress,
            blue: b1 + (b2 - b1) * progress,
            alpha: a1 + (a2 - a1) * progress
        )
    }

    private func applyGradientColors(animated: Bool) {
        if rexBaseHeroHeight > 0 {
            updateRexGeometryAndColors(animated: animated)
            return
        }

        let isDark = traitCollection.userInterfaceStyle == .dark
        let multiplier = min(max(intensityMultiplier, 0.0), 1.5)

        let primaryAlpha: CGFloat = (isDark ? 0.42 : 0.17) * multiplier
        let primaryMidAlpha: CGFloat = (isDark ? 0.18 : 0.07) * multiplier
        let secondaryAlpha: CGFloat = (isDark ? 0.30 : 0.12) * multiplier
        let secondaryMidAlpha: CGFloat = (isDark ? 0.12 : 0.05) * multiplier

        let companion = MarcoDominantColorExtractor.companionTint(for: currentPrimaryColor)
        let canvas = MarcoColors.canvasBackground.resolvedColor(with: traitCollection)

        let newPrimaryColors: [CGColor] = [
            currentPrimaryColor.withAlphaComponent(primaryAlpha).cgColor,
            currentPrimaryColor.withAlphaComponent(primaryMidAlpha).cgColor,
            currentPrimaryColor.withAlphaComponent(0.0).cgColor,
        ]
        let newSecondaryColors: [CGColor] = [
            companion.withAlphaComponent(secondaryAlpha).cgColor,
            companion.withAlphaComponent(secondaryMidAlpha).cgColor,
            companion.withAlphaComponent(0.0).cgColor,
        ]
        let newFadeColors: [CGColor] = [
            canvas.withAlphaComponent(0.0).cgColor,
            canvas.withAlphaComponent(isDark ? 0.52 : 0.45).cgColor,
            canvas.withAlphaComponent(1.0).cgColor,
        ]

        rexWashLayer.isHidden = true
        primaryBlobLayer.isHidden = false
        secondaryBlobLayer.isHidden = false
        canvasFadeLayer.isHidden = false

        let shouldAnimate = animated && !UIAccessibility.isReduceMotionEnabled
        if shouldAnimate {
            let duration: CFTimeInterval = 0.55
            animateColors(on: primaryBlobLayer, to: newPrimaryColors, duration: duration)
            animateColors(on: secondaryBlobLayer, to: newSecondaryColors, duration: duration)
            animateColors(on: canvasFadeLayer, to: newFadeColors, duration: 0.25)
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            primaryBlobLayer.colors = newPrimaryColors
            secondaryBlobLayer.colors = newSecondaryColors
            canvasFadeLayer.colors = newFadeColors
            CATransaction.commit()
        }
    }

    private func updateRexGeometryAndColors(animated: Bool) {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let canvas = MarcoColors.canvasBackground.resolvedColor(with: traitCollection)
        let edgeTone = currentAtmosphericEdgeColor

        let layerWidth = bounds.width
        let solidEndY = max(0, rexBaseHeroHeight + Self.rexSolidPastHero)
        let dissolveSpan: CGFloat = isDark ? 250.0 : 196.0
        let layerHeight = max(bounds.height, solidEndY + dissolveSpan + 80.0)

        func norm(_ y: CGFloat) -> NSNumber {
            NSNumber(value: Double(min(max(y / max(layerHeight, 1.0), 0.0), 1.0)))
        }

        // 7-stop continuous Rex vertical dissolve:
        // 0 -> solidEndY (rexBaseHeroHeight + 48pt), then smooth eased dissolve to canvasBackground.
        let locations: [NSNumber] = [
            0.0,
            norm(solidEndY),
            norm(solidEndY + dissolveSpan * 0.18),
            norm(solidEndY + dissolveSpan * 0.40),
            norm(solidEndY + dissolveSpan * 0.64),
            norm(solidEndY + dissolveSpan * 0.84),
            norm(solidEndY + dissolveSpan),
        ]

        let alphas: [CGFloat] = [1.0, 1.0, 0.86, 0.58, 0.28, 0.09, 0.0]
        let newRexColors: [CGColor] = alphas.map { alpha in
            Self.interpolateColor(from: canvas, to: edgeTone, progress: alpha).cgColor
        }

        lastRexBoundsSize = bounds.size

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rexWashLayer.bounds = CGRect(x: 0, y: 0, width: layerWidth, height: layerHeight)
        rexWashLayer.position = .zero
        rexWashLayer.transform = CATransform3DMakeTranslation(0, -rexScrollOffsetY, 0)
        rexWashLayer.isHidden = false
        primaryBlobLayer.isHidden = true
        secondaryBlobLayer.isHidden = true
        canvasFadeLayer.isHidden = true
        rexWashLayer.locations = locations
        CATransaction.commit()

        let shouldAnimate = animated && !UIAccessibility.isReduceMotionEnabled
        if shouldAnimate {
            animateColors(on: rexWashLayer, to: newRexColors, duration: 0.42)
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rexWashLayer.colors = newRexColors
            CATransaction.commit()
        }
    }

    private func animateColors(on gradientLayer: CAGradientLayer, to newColors: [CGColor], duration: CFTimeInterval) {
        let animation = CABasicAnimation(keyPath: "colors")
        animation.fromValue = gradientLayer.presentation()?.colors ?? gradientLayer.colors
        animation.toValue = newColors
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        gradientLayer.colors = newColors
        gradientLayer.add(animation, forKey: "marcoAmbientColors")
    }
}
