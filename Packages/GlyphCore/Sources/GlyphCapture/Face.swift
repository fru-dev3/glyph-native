import SwiftUI
#if os(macOS)
import AppKit
#endif

/// An agent's face (moved from Glyph Bot to GlyphCapture on 2026-10-30, so every Glyph app's agents share it): two white eyes and a mouth on the agent's tile, alive the way a character is
/// (Grok's companions, Duolingo's Lily, Brilliant's Koji): it blinks and breathes at rest, leans in
/// while you type, glances away while it thinks, talks while the reply streams, tilts its head when it
/// waits on you, hops once when something is saved, and droops when a turn fails. Every mood eases
/// back to rest. Tap it for a wink. Drawn here, no images, no emoji. With Reduce Motion the face holds
/// still and only its expression changes. `FaceTile` is the face on its coloured tile, with `ThinkingDots`,
/// `springIn` and `settle` the shared motion of every Glyph chat.
public enum FaceMood: String, CaseIterable, Sendable {
    case rest, listening, thinking, speaking, asking, happy, sad
}

/// What one frame of a face looks like, as fractions of its size.
public struct FacePose: Equatable {
    public var eyeW: CGFloat = 0.12, eyeH: CGFloat = 0.17, eyeGap: CGFloat = 0.34, eyeY: CGFloat = 0.5
    public var gazeX: CGFloat = 0, gazeY: CGFloat = 0
    public var smile: CGFloat = 0.5      // -1 frown .. 1 grin
    public var mouthW: CGFloat = 0.26, mouthY: CGFloat = 0.72
    public var open: CGFloat = 0         // 0 closed .. 1 wide
    public var arcs: CGFloat = 0         // 1: happy ^ ^ eyes
    public var tilt: CGFloat = 0         // degrees
    public var scale: CGFloat = 1
    /// The head's turn round its sphere (degrees, positive to the right as you look at it) and nod
    /// (positive up); `FaceSphere` caps them at 28 and 12.
    public var yaw: CGFloat = 0, pitch: CGFloat = 0

    public static func of(_ mood: FaceMood) -> FacePose {
        var p = FacePose()
        switch mood {
        case .rest: break
        case .listening: p.eyeW = 0.15; p.eyeH = 0.22; p.gazeY = 0.05; p.smile = 0.35; p.mouthW = 0.2; p.scale = 1.04; p.pitch = 4
        case .thinking: p.eyeH = 0.15; p.gazeX = 0.07; p.gazeY = -0.07; p.smile = 0.05; p.mouthW = 0.16
        case .speaking: p.smile = 0.3; p.open = 0.45; p.yaw = 10 // turned a little toward its words
        case .asking: p.eyeW = 0.14; p.eyeH = 0.21; p.smile = 0.2; p.mouthW = 0.18; p.tilt = -7
        case .happy: p.arcs = 1; p.smile = 1; p.mouthW = 0.32; p.open = 0.25
        case .sad: p.eyeH = 0.14; p.eyeY = 0.53; p.gazeY = 0.05; p.smile = -0.7; p.mouthW = 0.2; p.mouthY = 0.76
        }
        return p
    }

    public static func mix(_ a: FacePose, _ b: FacePose, _ t: CGFloat) -> FacePose {
        func m(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        return FacePose(eyeW: m(a.eyeW, b.eyeW), eyeH: m(a.eyeH, b.eyeH), eyeGap: m(a.eyeGap, b.eyeGap), eyeY: m(a.eyeY, b.eyeY),
                        gazeX: m(a.gazeX, b.gazeX), gazeY: m(a.gazeY, b.gazeY), smile: m(a.smile, b.smile), mouthW: m(a.mouthW, b.mouthW),
                        mouthY: m(a.mouthY, b.mouthY), open: m(a.open, b.open), arcs: m(a.arcs, b.arcs), tilt: m(a.tilt, b.tilt), scale: m(a.scale, b.scale),
                        yaw: m(a.yaw, b.yaw), pitch: m(a.pitch, b.pitch))
    }

    /// The living part: blinks, breath, the thinking glance, talking, the hop and the wink, at time
    /// `t` seconds, `since` seconds into the current mood. `seed` keeps faces from blinking together.
    public func alive(_ mood: FaceMood, t: Double, since: Double, seed: Int, wink: Double?) -> (FacePose, blink: CGFloat, winkL: CGFloat, hop: CGFloat) {
        var p = self
        // Breathing, slow and small.
        p.scale *= 1 + 0.012 * CGFloat(sin(t * 1.7 + Double(seed)))
        // A blink every 3 to 5.6 s, 0.14 s long, never while happy (the eyes are arcs).
        let period = 3.0 + Double(abs(seed) % 27) / 10
        let phase = (t + Double(abs(seed) % 13) * 0.37).truncatingRemainder(dividingBy: period)
        var blink: CGFloat = phase < 0.14 ? CGFloat(1 - abs(phase - 0.07) / 0.07) : 0
        if mood == .happy { blink = 0 }
        switch mood {
        case .thinking: // glance up-right, then up-left, every 2.4 s
            let g = sin(t * 2 * .pi / 2.4)
            p.gazeX = 0.07 * CGFloat(g)
        case .speaking: // the mouth follows a talking rhythm
            let a = abs(sin(t * 10.5)) * 0.6 + abs(sin(t * 6.3 + 1)) * 0.4
            p.open = 0.15 + 0.75 * CGFloat(a)
        case .listening: // small nods
            p.gazeY += 0.012 * CGFloat(sin(t * 3))
        case .asking: // one head tilt on arrival, then it holds
            p.tilt *= CGFloat(min(1, since / 0.35))
        case .rest: // now and then a look to one side and back (1.4 s every 7 to 9 s), never frozen
            let every = 7.0 + Double(abs(seed) % 21) / 10
            let k = (t + Double(abs(seed) % 17) * 0.53).truncatingRemainder(dividingBy: every) / 1.4
            if k < 1 { p.gazeX += 0.06 * CGFloat(sin(.pi * k)) * (abs(seed) % 2 == 0 ? 1 : -1) }
        default: break
        }
        // Happy: one hop on arrival (0.45 s).
        var hop: CGFloat = 0
        if mood == .happy, since < 0.45 { hop = CGFloat(sin(.pi * since / 0.45)) * 0.09 }
        // A tap: a wink and a little hop (0.5 s).
        var winkL: CGFloat = 0
        if let w = wink, t - w < 0.5, t >= w {
            let k = (t - w) / 0.5
            winkL = CGFloat(sin(.pi * k))
            hop = max(hop, CGFloat(sin(.pi * k)) * 0.06)
            p.smile = max(p.smile, 0.8)
        }
        return (p, blink, winkL, hop)
    }
}

/// The features only (white), drawn in a square; the caller draws the tile behind. Moving, it is a
/// `FaceRig`: springs carry it between moods, the eyes lead and the head follows, it blinks at
/// random, glances about at rest and (on the Mac, in the key window) turns gently toward the pointer.
/// Small faces draw at 30 fps, large ones or any under `.faceFullRate()` at 60; off screen, none.
public struct FaceFeatures: View {
    var mood: FaceMood
    var size: CGFloat
    var seed: Int = 0
    var ink: Color = .white
    public init(mood: FaceMood, size: CGFloat, seed: Int = 0, ink: Color = .white) {
        self.mood = mood; self.size = size; self.seed = seed; self.ink = ink
        _rig = State(initialValue: FaceRig(seed: Double(abs(seed) % 997) / 997, mood: mood))
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.faceFullRate) private var fullRate
    @Environment(\.faceInBody) private var inBody
    @State private var rig: FaceRig
    @State private var wink: Date?
    @State private var visible = true

    /// Tests and screenshots can ask for Reduce Motion: STUDIO_REDUCE_MOTION=1.
    public static let forceStill = ProcessInfo.processInfo.environment["STUDIO_REDUCE_MOTION"] == "1"

    public var body: some View {
        Group {
            if reduceMotion || Self.forceStill {
                FaceDrawing(pose: .of(mood), blink: 0, winkL: 0, hop: 0, size: size, ink: ink)
                    .animation(.easeOut(duration: 0.2), value: mood)
            } else {
                TimelineView(.animation(minimumInterval: 1 / (fullRate || size >= 56 ? 60 : 30), paused: !visible)) { ctx in
                    let live = frame(ctx.date.timeIntervalSinceReferenceDate)
                    FaceDrawing(pose: live.pose, blink: live.blink, winkL: live.winkL, hop: live.hop, size: size, ink: ink)
                }
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onTapGesture { if !reduceMotion && !Self.forceStill { wink = .now } }
        #if os(macOS)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rig.frame = $0 }
        #endif
        .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityHidden(true)
    }

    private func frame(_ now: Double) -> (pose: FacePose, blink: CGFloat, winkL: CGFloat, hop: CGFloat) {
        rig.set(mood, at: now)
        #if os(macOS)
        rig.pointer = nil
        if mood == .rest, NSApp.isActive, let w = NSApp.keyWindow, let cv = w.contentView {
            let p = w.mouseLocationOutsideOfEventStream
            let f = rig.frame
            rig.pointer = FaceRig.gaze(dx: p.x - f.midX, dy: (cv.bounds.height - p.y) - f.midY, size: size)
        }
        #endif
        var (pose, blink) = rig.step(to: now)
        // Happy: one hop on arrival (0.45 s), unless a `faceBody` hops the whole tile.
        var hop: CGFloat = 0
        let since = now - rig.since
        if !inBody, mood == .happy, since < 0.45 { hop = CGFloat(sin(.pi * since / 0.45)) * 0.09 }
        // A tap: a wink and a little hop (0.5 s).
        var winkL: CGFloat = 0
        if let w = wink?.timeIntervalSinceReferenceDate, now - w < 0.5, now >= w {
            let k = (now - w) / 0.5
            winkL = CGFloat(sin(.pi * k))
            if !inBody { hop = max(hop, CGFloat(sin(.pi * k)) * 0.06) }
            pose.smile = max(pose.smile, 0.8)
            blink = 0
        }
        return (pose, blink, winkL, hop)
    }
}

/// One still frame. The features sit on a sphere as wide as the tile: a turned head moves each edge
/// round it (`FaceSphere.map`), so the near eye widens and the far one narrows toward the edge.
public struct FaceDrawing: View {
    let pose: FacePose
    let blink: CGFloat, winkL: CGFloat, hop: CGFloat
    let size: CGFloat
    let ink: Color
    public init(pose: FacePose, blink: CGFloat, winkL: CGFloat, hop: CGFloat, size: CGFloat, ink: Color) { self.pose = pose; self.blink = blink; self.winkL = winkL; self.hop = hop; self.size = size; self.ink = ink }

    public var body: some View {
        Canvas { ctx, s in
            let w = s.width
            ctx.translateBy(x: w / 2, y: w / 2 - hop * w)
            ctx.rotate(by: .degrees(pose.tilt))
            ctx.scaleBy(x: pose.scale, y: pose.scale)
            ctx.translateBy(x: -w / 2, y: -w / 2)
            let yaw = Double(min(FaceSphere.maxYaw, max(-FaceSphere.maxYaw, pose.yaw)))
            let nod = -Double(min(FaceSphere.maxPitch, max(-FaceSphere.maxPitch, pose.pitch)))
            func X(_ x: CGFloat) -> CGFloat { FaceSphere.map(x, center: w / 2, radius: w / 2, turn: yaw) }
            func Y(_ y: CGFloat) -> CGFloat { FaceSphere.map(y, center: w / 2, radius: w / 2, turn: nod) }
            func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: X(x), y: Y(y)) }
            let cx = w / 2 + pose.gazeX * w, ey = pose.eyeY * w + pose.gazeY * w
            let line = max(1.4, w * 0.07)
            for (i, side) in [-1.0, 1.0].enumerated() {
                let x = cx + CGFloat(side) * pose.eyeGap * w / 2
                let shut = i == 0 ? max(blink, winkL) : blink
                if pose.arcs > 0.5 {
                    // ^ eyes
                    var p = Path()
                    p.move(to: P(x - pose.eyeW * w * 0.7, ey + pose.eyeH * w * 0.15))
                    p.addQuadCurve(to: P(x + pose.eyeW * w * 0.7, ey + pose.eyeH * w * 0.15),
                                   control: P(x, ey - pose.eyeH * w * 0.55))
                    ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: line, lineCap: .round))
                } else {
                    let h = max(line * 0.9, pose.eyeH * w * (1 - shut))
                    let x0 = X(x - pose.eyeW * w / 2), x1 = X(x + pose.eyeW * w / 2)
                    let y0 = Y(ey - h / 2), y1 = Y(ey + h / 2)
                    let r = CGRect(x: x0, y: y0, width: max(0.5, x1 - x0), height: max(0.5, y1 - y0))
                    ctx.fill(Path(roundedRect: r, cornerRadius: min(r.width, r.height) / 2), with: .color(ink))
                }
            }
            // The mouth: an open rounded shape when talking or laughing, a curve otherwise.
            let mx = cx, my = pose.mouthY * w + pose.gazeY * w * 0.5, mw = pose.mouthW * w
            if pose.open > 0.08 {
                let h = pose.open * w * 0.16 + line * 0.6
                var p = Path()
                p.move(to: P(mx - mw / 2, my - h * 0.2))
                p.addQuadCurve(to: P(mx + mw / 2, my - h * 0.2), control: P(mx, my - h * 0.2 - pose.smile * w * 0.04))
                p.addQuadCurve(to: P(mx - mw / 2, my - h * 0.2), control: P(mx, my + h * 1.6))
                p.closeSubpath()
                ctx.fill(p, with: .color(ink))
            } else {
                var p = Path()
                p.move(to: P(mx - mw / 2, my))
                p.addQuadCurve(to: P(mx + mw / 2, my), control: P(mx, my + pose.smile * w * 0.16))
                ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: line, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
    }
}

public extension EnvironmentValues {
    /// Faces here draw at the full frame rate (the open chat); elsewhere small ones draw at 30 fps.
    @Entry var faceFullRate = false
}
extension EnvironmentValues {
    /// Set by `faceBody`: the tile hops, so the features do not hop again inside it.
    @Entry var faceInBody = false
}

public extension View {
    /// Every face inside draws at the full frame rate (the open chat).
    func faceFullRate(_ on: Bool = true) -> some View { environment(\.faceFullRate, on) }
}

extension FaceMood {
    /// A stable number per agent, so faces in a list don't blink in step.
    public static func seed(_ s: String) -> Int { s.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 997 } }
}

// MARK: The chat's living pieces (2026-10-30: "lively, not dead, both on my side and on the side of the agent")

/// An agent's character: its coloured tile with the living face. Working, it bobs on its job; done, it
/// nods with a spring and smiles, then settles back to rest (blinking, glancing about); a question tilts
/// its head; a failure droops it. With Reduce Motion only the expression changes. Named, it is one
/// accessibility element ("Time, working"), identifier `agent-face`, value the mood it shows
/// ("working" while thinking), so tests can see the turn; unnamed, VoiceOver skips it.
public struct FaceTile: View {
    let color: Color, size: CGFloat, mood: FaceMood, seed: Int, name: String?
    public init(color: Color, size: CGFloat, mood: FaceMood, seed: Int = 0, name: String? = nil) {
        self.color = color; self.size = size; self.mood = mood; self.seed = seed; self.name = name
        _shown = State(initialValue: mood)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: FaceMood
    @State private var nods = 0
    private var still: Bool { reduceMotion || FaceFeatures.forceStill }

    public var body: some View {
        let working = shown == .thinking && !still
        RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(color)
            .frame(width: size, height: size)
            .overlay { FaceFeatures(mood: shown, size: size, seed: seed) }
            // Working: a small walk in place, the head bobbing and turning. Paused (not removed) at rest, so
            // the face keeps its state; the offset eases back to zero with the mood's spring.
            .modifier(Bob(on: working, size: size, seed: seed))
            .rotationEffect(.degrees(still || shown != .asking ? 0 : -8), anchor: .bottom)
            .offset(y: still || shown != .sad ? 0 : size * 0.05)
            .keyframeAnimator(initialValue: 1.0, trigger: nods) { v, s in v.scaleEffect(s, anchor: .bottom) } keyframes: { _ in
                SpringKeyframe(1.16, duration: 0.16, spring: .snappy)
                SpringKeyframe(0.95, duration: 0.14, spring: .snappy)
                SpringKeyframe(1, duration: 0.4, spring: .bouncy)
            }
            .animation(still ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.58), value: shown)
            .task(id: mood) {
                shown = mood
                guard mood == .happy else { return }
                if !still { nods += 1 }
                do { try await Task.sleep(for: .seconds(1.8)); shown = .rest } catch {}  // the smile, then back to rest
            }
            .accessibilityElement()
            .accessibilityLabel(name ?? "")
            .accessibilityValue(shown == .thinking ? "working" : shown.rawValue)
            .accessibilityIdentifier("agent-face")
            .accessibilityHidden(name == nil)
    }
}

private struct Bob: ViewModifier {
    let on: Bool, size: CGFloat, seed: Int
    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !on)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate + Double(seed % 10)
            content
                .offset(x: on ? size * 0.05 * sin(t * 4) : 0, y: on ? -abs(sin(t * 8)) * size * 0.07 : 0)
                .rotationEffect(.degrees(on ? 4 * sin(t * 4) : 0), anchor: .bottom)
        }
    }
}

/// Three dots rising in turn: "working on it" for an agent, "still talking" on your side. Small and soft;
/// with Reduce Motion they only fade in turn, and in still screenshots they hold.
public struct ThinkingDots: View {
    var color: Color, size: CGFloat
    public init(color: Color = .secondary, size: CGFloat = 6) { self.color = color; self.size = size }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: FaceFeatures.forceStill)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: size * 0.65) {
                ForEach(0..<3, id: \.self) { i in
                    let k = FaceFeatures.forceStill ? 0.5 : max(0, sin(t * 2 * .pi / 1.1 - Double(i) * 0.9))
                    Circle().fill(color).frame(width: size, height: size)
                        .opacity(0.4 + 0.6 * k)
                        .offset(y: reduceMotion ? 0 : -k * size * 0.7)
                }
            }
        }
        .frame(height: size * 2)
        .accessibilityHidden(true)
    }
}

public extension View {
    /// A chat bubble's entrance: it springs up from its corner (`.leading` for the agent, `.trailing` for
    /// you). With Reduce Motion it fades in.
    func springIn(from edge: HorizontalEdge) -> some View { modifier(SpringIn(edge: edge)) }
    /// A small pop each time `value` changes: an answer landing where "working" was.
    func settle<T: Equatable & Sendable>(on value: T) -> some View { modifier(Settle(value: value)) }
}

private struct SpringIn: ViewModifier {
    let edge: HorizontalEdge
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        let still = reduceMotion || FaceFeatures.forceStill
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown || still ? 1 : 0.82, anchor: edge == .leading ? .bottomLeading : .bottomTrailing)
            .offset(y: shown || still ? 0 : 12)
            .onAppear { withAnimation(still ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.6)) { shown = true } }
    }
}

private struct Settle<T: Equatable & Sendable>: ViewModifier {
    let value: T
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        if reduceMotion || FaceFeatures.forceStill { content } else {
            content.keyframeAnimator(initialValue: 1.0, trigger: value) { v, s in v.scaleEffect(s, anchor: .leading) } keyframes: { _ in
                SpringKeyframe(1.045, duration: 0.14, spring: .snappy)
                SpringKeyframe(1, duration: 0.45, spring: .bouncy)
            }
        }
    }
}

// MARK: The tile's own motion (2026-12-04, adapted from AppuBot's botMotion.ts and botAvatar.css, Apache 2.0)

public extension View {
    /// An agent's whole tile (its shape with the face on it) alive as one body. Thinking, where `dots`
    /// is on (the open chat), it shrinks into the middle of three dots of its `color` that light in
    /// turn, and grows back when words arrive. Turning happy it hops once, squashing and stretching
    /// with its volume kept (`FaceBody.squash`). Pressed it squashes to 1.1 x 0.88 and springs back
    /// past its size. With Reduce Motion none of it: only the face's expression changes.
    func faceBody(mood: FaceMood, color: Color, size: CGFloat, dots: Bool = false) -> some View {
        modifier(FaceBody(mood: mood, color: color, size: size, dots: dots))
    }
}

public struct FaceBody: ViewModifier {
    let mood: FaceMood, color: Color, size: CGFloat, dots: Bool

    /// Volume-preserving squash (k > 0: wider and shorter) or stretch (k < 0), as (x, y) scales.
    public static func squash(_ k: Double) -> (x: Double, y: Double) { (1 / (1 - k), 1 - k) }
    /// The three dots, as fractions of the tile: radius, spacing, the body's shrunk scale, unlit
    /// opacity, and one cycle in seconds (each dot lit for its last third).
    static let dotR = 0.098, dotGap = 0.314, shrunk = 0.223, dim = 0.55, cycle = 1.38

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var pressed = false
    @State private var hops = 0
    private var still: Bool { reduceMotion || FaceFeatures.forceStill }

    struct Hop { var sx = 1.0, sy = 1.0, y = 0.0 }

    public func body(content: Content) -> some View {
        let folded = dots && mood == .thinking && !still
        let s = Self.self
        content
            .environment(\.faceInBody, true)
            .animation(.spring(response: 0.32, dampingFraction: 0.8)) { $0.scaleEffect(folded ? s.shrunk : 1) }
            .animation(folded ? .easeIn(duration: 0.09).delay(0.18) : .easeOut(duration: 0.1).delay(0.07)) { $0.opacity(folded ? 0 : 1) }
            .overlay {
                if dots && !still {
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: !folded)) { ctx in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        ZStack {
                            ForEach(0..<3, id: \.self) { i in
                                // Left lights first, then the middle, then the right.
                                let k = Self.lit(t + Double(2 - i) * s.cycle / 3)
                                Circle().fill(color)
                                    .frame(width: 2 * s.dotR * size, height: 2 * s.dotR * size)
                                    .scaleEffect(1 + 0.21 * k)
                                    .offset(y: -0.021 * size * k)
                                    .opacity(s.dim + (1 - s.dim) * k)
                                    .scaleEffect(folded || i == 1 ? 1 : 0.01)
                                    .offset(x: CGFloat(i - 1) * s.dotGap * size)
                                    .opacity(folded ? 1 : 0)
                                    .animation(folded ? .easeOut(duration: 0.1).delay(i == 1 ? 0.18 : 0.27) : .easeIn(duration: 0.1), value: folded)
                            }
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .keyframeAnimator(initialValue: Hop(), trigger: hops) { v, h in
                v.scaleEffect(x: h.sx, y: h.sy, anchor: .bottom).offset(y: -h.y * size)
            } keyframes: { _ in
                // A soft crouch, up and a soft landing, settled inside a second.
                KeyframeTrack(\.sx) {
                    CubicKeyframe(1, duration: 0.08)
                    CubicKeyframe(Self.squash(0.06).x, duration: 0.13)
                    CubicKeyframe(Self.squash(-0.05).x, duration: 0.15)
                    CubicKeyframe(1, duration: 0.19)
                    CubicKeyframe(Self.squash(0.04).x, duration: 0.09)
                    CubicKeyframe(1, duration: 0.2)
                }
                KeyframeTrack(\.sy) {
                    CubicKeyframe(1, duration: 0.08)
                    CubicKeyframe(Self.squash(0.06).y, duration: 0.13)
                    CubicKeyframe(Self.squash(-0.05).y, duration: 0.15)
                    CubicKeyframe(1, duration: 0.19)
                    CubicKeyframe(Self.squash(0.04).y, duration: 0.09)
                    CubicKeyframe(1, duration: 0.2)
                }
                KeyframeTrack(\.y) {
                    CubicKeyframe(0, duration: 0.21)
                    CubicKeyframe(0.07, duration: 0.2)
                    CubicKeyframe(0, duration: 0.2)
                }
            }
            .scaleEffect(x: pressed && !still ? 1.1 : 1, y: pressed && !still ? 0.88 : 1, anchor: .bottom)
            .animation(pressed ? .easeOut(duration: 0.09) : .timingCurve(0.34, 2.1, 0.55, 1, duration: 0.5), value: pressed)
            .simultaneousGesture(LongPressGesture(minimumDuration: 30, maximumDistance: 12).updating($pressed) { v, s, _ in s = v })
            .onChange(of: mood) { old, new in if new == .happy, old != .happy, !still { hops += 1 } }
    }

    /// How lit a dot is `t` seconds into its cycle: dim, then lit for the last third, 0..1.
    static func lit(_ t: Double) -> Double {
        let x = t.truncatingRemainder(dividingBy: cycle) / cycle
        guard x >= 2.0 / 3 else { return 0 }
        return sin((x - 2.0 / 3) * 3 * .pi)
    }
}
