// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import UIKit
import XCTest

@MainActor
final class DynamicPillPreviewTests: XCTestCase {
    func testOneWayDeckAndSwipeThresholds() {
        typealias Pill = MarcoDynamicPillView
        var card = Pill.Card.brand
        for next in [Pill.Card.resume, .source, .cloud, .favorites, .brand] {
            card = card.next
            XCTAssertEqual(card, next)
        }
        for delta in [CGPoint(x: 0, y: 28), CGPoint(x: -40, y: 0), CGPoint(x: 0, y: -18),
                      CGPoint(x: 35, y: 0), CGPoint(x: -28, y: 32)] {
            XCTAssertTrue(Pill.commits(delta, velocity: .zero, width: 240))
        }
        let short = CGPoint(x: 16, y: 0)
        XCTAssertFalse(Pill.commits(short, velocity: CGPoint(x: -330, y: 0), width: 240))
        XCTAssertTrue(Pill.commits(short, velocity: CGPoint(x: 330, y: 0), width: 240))
        XCTAssertFalse(Pill.commits(.zero, velocity: CGPoint(x: 800, y: 0), width: 240))
    }

    func testBrandAndResumeOnGlass() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }

        // High-contrast artwork behind the material makes contrast and clipping easy to inspect.
        let art = CAGradientLayer()
        art.colors = [UIColor.systemIndigo.cgColor, UIColor.systemOrange.cgColor, UIColor.systemTeal.cgColor]
        art.startPoint = CGPoint(x: 0, y: 0.3)
        art.endPoint = CGPoint(x: 1, y: 0.7)
        art.frame = host.view.bounds
        host.view.layer.addSublayer(art)
        // A thin, off-axis line makes the change in refraction at the capsule edge visible.
        for offset in [65, 110] {
            let line = CALayer()
            line.bounds = CGRect(x: 0, y: 0, width: 4, height: 220)
            line.position = CGPoint(x: art.bounds.midX + CGFloat(offset), y: art.bounds.midY)
            line.backgroundColor = UIColor.white.withAlphaComponent(0.72).cgColor
            line.setAffineTransform(CGAffineTransform(rotationAngle: 0.32))
            art.addSublayer(line)
        }
        let pill = MarcoDynamicPillView()
        host.view.addSubview(pill)
        pill.update(.source, .init(title: "电影频道", subtitle: "轻点切换片源", badge: "6 站"))
        pill.playbackReturned()
        XCTAssertEqual(pill.front, .brand)
        pill.update(.resume, .init(title: "钢铁之泪", subtitle: "04:38 / 12:14", badge: "续播", progress: 0.38))
        XCTAssertEqual(pill.front, .brand)

        var tapped: MarcoDynamicPillView.Card?
        var searchCount = 0
        var settingsCount = 0
        pill.onCard = { tapped = $0 }
        pill.onSearch = { searchCount += 1 }
        pill.onSettings = { settingsCount += 1 }

        for style in [UIUserInterfaceStyle.dark, .light] {
            host.overrideUserInterfaceStyle = style
            for width: CGFloat in [288, min(358, host.view.bounds.width - 32)] {
                pill.frame = CGRect(x: (host.view.bounds.width - width) / 2, y: host.view.bounds.midY - 34,
                                    width: width, height: 68)
                pill.layoutIfNeeded()
                let buttons = try XCTUnwrap(pill.accessibilityElements as? [UIButton])
                XCTAssertEqual(buttons.count, 3)
                let tray = try XCTUnwrap(pill.subviews.compactMap { $0 as? UIVisualEffectView }.first)
                #if compiler(>=6.2)
                if #available(iOS 26.0, *), !UIAccessibility.isReduceTransparencyEnabled {
                    XCTAssertTrue(tray.effect is UIGlassEffect)
                }
                #endif
                for control in buttons.dropFirst() {
                    XCTAssertTrue(control.superview === tray.contentView)
                    XCTAssertEqual(control.backgroundColor?.cgColor.alpha ?? 0, 0)
                }
                for button in buttons {
                    XCTAssertGreaterThanOrEqual(button.bounds.width, 44)
                    XCTAssertGreaterThanOrEqual(button.bounds.height, 44)
                    let center = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: pill)
                    XCTAssertTrue(pill.hitTest(center, with: nil) === button)
                    button.sendActions(for: .touchUpInside)
                }
                XCTAssertEqual(tapped, pill.front)
                try await Task.sleep(nanoseconds: 100_000_000)
                let rect = pill.frame.insetBy(dx: -12, dy: -18)
                let image = UIGraphicsImageRenderer(size: rect.size).image { _ in
                    host.view.drawHierarchy(in: host.view.bounds.offsetBy(dx: -rect.minX, dy: -rect.minY),
                                            afterScreenUpdates: true)
                }
                let snapshot = XCTAttachment(image: image)
                snapshot.name = "DynamicPill-\(pill.front)-\(style.rawValue)-\(Int(width))"
                snapshot.lifetime = .keepAlways
                add(snapshot)
            }
            pill.playbackReturned()
            XCTAssertEqual(pill.front, .resume)
        }
        XCTAssertEqual(searchCount, 4)
        XCTAssertEqual(settingsCount, 4)
    }
}
#endif
