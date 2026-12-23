import SwiftUI

/// The night's colours, the same in light and dark (Glyph Bot's `Ink.Night` and its cream).
public enum GlyphNight {
    public static let skyTop = Color(fixed: 0x03190A)
    public static let skyLow = Color(fixed: 0x0A3A17)
    public static let ground = Color(fixed: 0x135A25)
    public static let cream = Color(fixed: 0xF5F5F7)
    public static let shade = Color(fixed: 0xE6E6EA)
}

/// The family's night, drawn in code: an office-green sky, stars and four-point sparkles
/// twinkling (3.4 s), a pale moon with craters, two wisps crossing, a soft hill rising to the
/// right, a cream cloud floating 3.5 pt over 5.6 s with the app's figures peeking over it, and
/// the app's hero object standing on the hill. Ported from Glyph Bot's "Answer from your iPhone"
/// card (Mac/Screens/Team/PhoneCard.swift, 2026-12-04), so every app tells its own job in the
/// same picture. Reduce Motion (or STUDIO_REDUCE_MOTION=1 in tests) holds a still frame.
///
/// The hero is handed the scene's clock in seconds (0 when still), so it can move in step with
/// the sky. `wide` keeps the left half clear for words laid over it.
public struct GlyphScene<Hero: View, Figures: View>: View {
    let wide: Bool
    let hero: (Double) -> Hero
    let figures: Figures
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set by `GlyphBanner` when it draws its X: no star or wisp under the X's corner.
    @Environment(\.glyphSceneClearsCorner) private var clearsCorner
    private var still: Bool { reduceMotion || FaceFeatures.forceStill }
    private typealias Palette = GlyphNight

    public init(wide: Bool = false, @ViewBuilder hero: @escaping (Double) -> Hero, @ViewBuilder figures: () -> Figures) {
        self.wide = wide; self.hero = hero; self.figures = figures()
    }

    private static var stars: [(x: CGFloat, y: CGFloat, r: CGFloat, phase: Double, sparkle: Bool)] { [
        (0.06, 0.62, 1.0, 0.4, false), (0.30, 0.14, 1.1, 0.0, false), (0.38, 0.44, 3.2, 1.7, true), (0.47, 0.10, 0.9, 3.1, false),
        (0.58, 0.30, 1.0, 0.9, false), (0.66, 0.08, 3.6, 2.4, true), (0.80, 0.20, 1.2, 4.0, false), (0.90, 0.36, 2.8, 5.2, true),
        (0.96, 0.10, 0.9, 1.2, false), (0.22, 0.30, 0.8, 2.0, false),
    ] }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { tl in
            let t = still ? 0 : tl.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let moon = CGPoint(x: w * (wide ? 0.58 : 0.15), y: h * 0.30)
                let moonR: CGFloat = wide ? 22 : 15
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in sky(ctx, size, t: t, moon: moon, moonR: moonR) }
                    hero(t).position(x: w * (wide ? 0.90 : 0.80), y: h * 0.56)
                    cloud.position(x: w * (wide ? 0.72 : 0.40), y: h - (wide ? 34 : 26))
                        .offset(y: still ? 0 : 3.5 * sin(2 * .pi * t / 5.6))
                }
            }
        }
        .background(LinearGradient(colors: [Palette.skyTop, Palette.skyLow], startPoint: .top, endPoint: .bottom))
        .clipped()
        .accessibilityHidden(true)
    }

    private func sky(_ ctx: GraphicsContext, _ size: CGSize, t: Double, moon: CGPoint, moonR: CGFloat) {
        let w = size.width, h = size.height
        var ctx = ctx
        for (lift, alpha) in [(CGFloat(0.16), 0.45), (0, 1.0)] {
            var p = Path()
            p.move(to: CGPoint(x: 0, y: h * (0.86 - lift)))
            p.addQuadCurve(to: CGPoint(x: w, y: h * (0.62 - lift)), control: CGPoint(x: w * 0.55, y: h * (0.80 - lift)))
            p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.closeSubpath()
            ctx.fill(p, with: .color(Palette.ground.opacity(alpha)))
        }
        if clearsCorner {
            // The X sits 8 pt in with a 24 pt circle: keep a 48 pt square free of sky clutter.
            var keep = Path(CGRect(origin: .zero, size: size))
            keep.addRect(CGRect(x: w - 48, y: 0, width: 48, height: 48))
            ctx.clip(to: keep, style: FillStyle(eoFill: true))
        }
        for s in Self.stars {
            let glow = 0.35 + 0.65 * (0.5 + 0.5 * sin(2 * .pi * t / 3.4 + s.phase))
            let c = CGPoint(x: (wide ? 0.45 + s.x * 0.55 : s.x) * w, y: s.y * h)
            if s.sparkle {
                let r = s.r * (0.75 + 0.35 * glow), k = r * 0.22
                var p = Path()
                p.move(to: CGPoint(x: c.x, y: c.y - r))
                p.addLine(to: CGPoint(x: c.x + k, y: c.y - k)); p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                p.addLine(to: CGPoint(x: c.x + k, y: c.y + k)); p.addLine(to: CGPoint(x: c.x, y: c.y + r))
                p.addLine(to: CGPoint(x: c.x - k, y: c.y + k)); p.addLine(to: CGPoint(x: c.x - r, y: c.y))
                p.addLine(to: CGPoint(x: c.x - k, y: c.y - k)); p.closeSubpath()
                ctx.fill(p, with: .color(Palette.cream.opacity(glow)))
            } else {
                let r = s.r * (0.8 + 0.4 * glow)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(Palette.cream.opacity(glow)))
            }
        }
        let disc = CGRect(x: moon.x - moonR, y: moon.y - moonR, width: 2 * moonR, height: 2 * moonR)
        ctx.fill(Path(ellipseIn: disc.insetBy(dx: -moonR * 0.45, dy: -moonR * 0.45)), with: .color(Palette.cream.opacity(0.08)))
        ctx.fill(Path(ellipseIn: disc), with: .color(Palette.cream))
        for (dx, dy, r) in [(-0.35, -0.2, 0.22), (0.3, 0.25, 0.16), (0.05, -0.45, 0.1), (-0.15, 0.42, 0.12)] as [(CGFloat, CGFloat, CGFloat)] {
            let cr = r * moonR
            ctx.fill(Path(ellipseIn: CGRect(x: moon.x + dx * moonR - cr, y: moon.y + dy * moonR - cr, width: 2 * cr, height: 2 * cr)),
                     with: .color(Palette.shade))
        }
        for (i, (y, period)) in [(0.22, 19.0), (0.48, 26.0)].enumerated() {
            let start = wide ? w * 0.46 : -40, run = w - start + 20
            let x = start + CGFloat((t / period + Double(i) * 0.45).truncatingRemainder(dividingBy: 1)) * run
            ctx.fill(Path(roundedRect: CGRect(x: x, y: y * h, width: 30 - CGFloat(i) * 8, height: 2.5), cornerRadius: 1.25),
                     with: .color(Palette.cream.opacity(0.18)))
        }
    }

    /// The cream cloud: back puffs, the figures peeking over, the front edge over their chins.
    private var cloud: some View {
        let face: CGFloat = wide ? 40 : 34
        let width = face * 3 + (wide ? 64 : 48)
        return ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: -face * 0.42) {
                ForEach([0.75, 1.05, 0.9, 1.15, 0.7], id: \.self) { k in
                    Circle().fill(Palette.shade).frame(width: face * k, height: face * k)
                }
            }
            .padding(.bottom, face * 0.3)
            HStack(spacing: 4) { figures }
                .padding(.bottom, face * 0.42)
            Capsule().fill(Palette.cream).frame(width: width, height: face * 0.62)
                .overlay(alignment: .topLeading) { Circle().fill(Palette.cream).frame(width: face * 0.6).offset(x: width * 0.12, y: -face * 0.2) }
                .overlay(alignment: .topTrailing) { Circle().fill(Palette.cream).frame(width: face * 0.7).offset(x: -width * 0.1, y: -face * 0.24) }
        }
        .frame(width: width + 20, height: face * 2)
    }
}

public extension GlyphScene where Figures == EmptyView {
    /// A night with only the hero, the cloud empty.
    init(wide: Bool = false, @ViewBuilder hero: @escaping (Double) -> Hero) {
        self.init(wide: wide, hero: hero) { EmptyView() }
    }
}

/// A card that tells one thing the app does: the scene on top, a bold title, one plain sentence,
/// one green button, and an X on the scene when it can be put away (pass `close`). The same shape
/// as Glyph Bot's sidebar card. Identifiers: `banner`, `banner.action`, `banner.close`.
public struct GlyphBanner<Scene: View>: View {
    let title: String
    let lead: Text
    let action: String
    let perform: () -> Void
    let close: (() -> Void)?
    let sceneHeight: CGFloat
    let maxWidth: CGFloat
    let scene: Scene

    /// `maxWidth`: 460 by default; `.infinity` lets the card take a wide content column's full width.
    public init(title: String, lead: Text, action: String, sceneHeight: CGFloat = 120, maxWidth: CGFloat = 460,
                perform: @escaping () -> Void, close: (() -> Void)? = nil, @ViewBuilder scene: () -> Scene) {
        self.title = title; self.lead = lead; self.action = action; self.sceneHeight = sceneHeight; self.maxWidth = maxWidth
        self.perform = perform; self.close = close; self.scene = scene()
    }

    #if os(iOS)
    private let titleSize: CGFloat = 19, leadSize: CGFloat = 15, buttonSize: CGFloat = 15, buttonHeight: CGFloat = 40
    #else
    private let titleSize: CGFloat = 16, leadSize: CGFloat = 13, buttonSize: CGFloat = 13, buttonHeight: CGFloat = 30
    #endif

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            scene
                .environment(\.glyphSceneClearsCorner, close != nil)
                .frame(height: sceneHeight)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topTrailing) {
                    if let close {
                        Button(action: close) {
                            Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                                .foregroundStyle(GlyphNight.cream)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.white.opacity(0.14)))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Hide")
                        .accessibilityLabel("Hide")
                        .glyphProbe("banner.close")
                        .padding(8)
                    }
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: titleSize, weight: .bold)).foregroundStyle(.primary)
                lead.font(.system(size: leadSize)).foregroundStyle(.secondary)
                Button(action: perform) {
                    HStack(spacing: 4) {
                        Text(action).font(.system(size: buttonSize, weight: .semibold))
                        Image(systemName: "chevron.right").font(.system(size: buttonSize - 3, weight: .bold))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 16).frame(height: buttonHeight)
                    .background(Capsule().fill(Color.officeGreen)).contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .glyphProbe("banner.action")
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
        }
        .background(Color.primary.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .frame(maxWidth: maxWidth)
        .accessibilityElement(children: .contain)
        .glyphProbe("banner")
    }
}

extension Color {
    /// One sRGB value, the same in light and dark.
    init(fixed hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

public extension EnvironmentValues {
    /// True under a `GlyphBanner` with an X: the scene leaves the top-right corner bare.
    @Entry var glyphSceneClearsCorner = false
}
