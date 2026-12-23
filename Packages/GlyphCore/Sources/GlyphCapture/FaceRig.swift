import Foundation
import CoreGraphics

// The face's motion as springs, never fixed timings (2026-12-04, adapted from AppuBot's chat-core
// botRig.ts and botMotion.ts, Apache License 2.0; only the motion, never its look). Every value the
// face shows is pulled toward its mood's pose by a damped spring, so a change half way never jumps.
// The eyes lead and the head follows 130 ms later. The head turns on a sphere, so the far side
// narrows. Blinks come at random, now and then twice. Pure maths: Face.swift only draws what it says.

/// A damped spring: how fast (Hz) and how much it settles without ringing (1: none).
public struct FaceSpring: Sendable, Equatable {
    public let hz: Double, damping: Double
    public init(hz: Double, damping: Double) { self.hz = hz; self.damping = damping }

    /// The head slow and calm, the eyes quick (a saccade), their size and the happy eyes between.
    public static let head = FaceSpring(hz: 1.6, damping: 0.86)
    public static let eyes = FaceSpring(hz: 6.5, damping: 0.92)
    public static let size = FaceSpring(hz: 4.5, damping: 0.8)
    public static let happy = FaceSpring(hz: 3.6, damping: 1)
    /// How long after the eyes the head starts toward a new look, seconds.
    public static let lead = 0.13

    /// One step of `dt` seconds toward `target`: semi-implicit Euler in steps of at most 1/120 s,
    /// so a long frame never blows it up.
    public func step(_ x: inout Double, _ v: inout Double, to target: Double, dt: Double) {
        guard dt > 0 else { return }
        let w = 2 * Double.pi * hz
        let n = max(1, Int((dt * 120).rounded(.up)))
        let h = dt / Double(n)
        for _ in 0..<n {
            v += (w * w * (target - x) - 2 * damping * w * v) * h
            x += v * h
        }
    }
}

/// The face painted on a sphere: turning the head moves each point round it, seen straight on.
public enum FaceSphere {
    /// The most the head turns (yaw) and nods (pitch), degrees.
    public static let maxYaw: Double = 28, maxPitch: Double = 12

    /// Where a point at `v` goes round a sphere of radius `r` at `c` turned by `degrees`:
    /// c + r * sin(asin((v - c) / r) + turn). Facing you (0) it is `v` itself; the far side narrows.
    public static func map(_ v: CGFloat, center c: CGFloat, radius r: CGFloat, turn degrees: Double) -> CGFloat {
        guard r > 0 else { return v }
        let u = Double(min(1, max(-1, (v - c) / r)))
        return c + r * CGFloat(sin(asin(u) + degrees * .pi / 180))
    }
}

/// One natural blink: the lids close (70 ms, easing in), hold (40 ms), open (140 ms, easing out).
public enum FaceBlink {
    public static let close = 0.07, hold = 0.04, open = 0.14
    public static var length: Double { close + hold + open }
    /// How closed the eyes are `t` seconds into a blink, 0 open .. 1 shut.
    public static func closed(_ t: Double) -> CGFloat {
        if t <= 0 || t >= length { return 0 }
        if t < close { return CGFloat((t / close) * (t / close)) }
        if t < close + hold { return 1 }
        let k = 1 - (t - close - hold) / open
        return CGFloat(k * k)
    }
    /// The next blink after one at `now`: 2.2 to 5.7 s away, or a second one straight after (0.32 s)
    /// one time in five. `r1`, `r2` are 0..1 draws.
    public static func next(after now: Double, _ r1: Double, _ r2: Double) -> Double {
        r1 < 0.2 ? now + 0.32 : now + 2.2 + r2 * 3.5
    }
}

/// A stable 0..1 from a name (FNV-1a), so a row of faces never moves in step.
public func faceMotionSeed(_ key: String) -> Double {
    let h = key.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
    return Double(h % 1000) / 1000
}

/// One moving face: its springs, its clock, its blinks and glances. Plain state, stepped each frame
/// by `FaceFeatures`; a reference so the frames share it without redrawing the view around it.
@MainActor
public final class FaceRig {
    /// The sprung parts of the pose, in this order.
    enum Slot: Int, CaseIterable { case gazeX, gazeY, open, yaw, pitch, tilt, eyeW, eyeH, eyeY, mouthW, mouthY, scale, smile, arcs }
    static let springs: [FaceSpring] = [.eyes, .eyes, .eyes, .head, .head, .head, .size, .size, .size, .size, .size, .size, .happy, .happy]

    var x = [Double](repeating: 0, count: Slot.allCases.count)
    var v = [Double](repeating: 0, count: Slot.allCases.count)
    var now = -1.0
    public private(set) var mood: FaceMood = .rest
    var since = 0.0
    var rnd: UInt64
    var blinkAt = -1e9, nextBlink = 0.0
    var glanceAt = -1e9, glanceDir = 0.0, nextGlance = 0.0
    let offset: Double
    /// The pointer's pull at rest (Mac): head yaw and pitch, eyes x and y; nil looks at you.
    public var pointer: (yaw: Double, pitch: Double, x: Double, y: Double)?
    /// Where the face sits in the window (top-left points), for the pointer.
    public var frame: CGRect = .zero

    public init(seed: Double, mood: FaceMood = .rest) {
        offset = seed
        rnd = UInt64(seed * 4_294_967_296) | 1
        self.mood = mood
        let t = Self.targets(FacePose.of(mood))
        x = t
    }

    func random() -> Double {
        // SplitMix64: each face draws its own sequence from its seed.
        rnd &+= 0x9E3779B97F4A7C15
        var z = rnd
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }

    static func targets(_ p: FacePose) -> [Double] {
        [p.gazeX, p.gazeY, p.open, p.yaw, p.pitch, p.tilt, p.eyeW, p.eyeH, p.eyeY, p.mouthW, p.mouthY, p.scale, p.smile, p.arcs].map(Double.init)
    }

    /// A new mood: the springs carry the face there from wherever it is.
    public func set(_ m: FaceMood, at t: Double) {
        guard m != mood else { return }
        mood = m; since = t; glanceDir = 0
        nextBlink = t + 0.6 + random() * 1.8
    }

    /// Looks over a mood's loop: [seconds in, head yaw, head pitch, eyes x, eyes y]. The eyes go at
    /// the time given, the head `FaceSpring.lead` later.
    typealias Beat = (t: Double, yaw: Double, pitch: Double, ex: Double, ey: Double)
    /// Thinking: up to one side, hold, then the other (AppuBot's "ponder").
    static let ponder: (length: Double, beats: [Beat]) = (5.2, [(0, 0, 0, 0, 0), (0.7, -16, 7, -0.024, -0.016), (2.7, 16, 7, 0.024, -0.016), (4.6, 0, 0, 0, 0)])
    /// A resting glance to the right (mirrored for the left): eyes go, head follows, holds, looks back.
    static let glance: (length: Double, beats: [Beat]) = (2.2, [(0, 14, 3, 0.028, -0.006), (1.5, 0, 0, 0, 0)])

    static func beat(_ beats: [Beat], at t: Double) -> Beat {
        var at = beats[0]
        for b in beats where b.t <= t { at = b }
        return at
    }

    /// Step the springs to `t` seconds and return the pose to draw, with how closed the eyes are.
    public func step(to t: Double) -> (pose: FacePose, blink: CGFloat) {
        let dt = now < 0 ? 0 : min(0.1, max(0, t - now))
        now = t
        var target = Self.targets(FacePose.of(mood))
        func add(_ beats: [Beat], _ at: Double, _ dir: Double) {
            let e = Self.beat(beats, at: at), h = Self.beat(beats, at: at - FaceSpring.lead)
            target[Slot.gazeX.rawValue] += dir * e.ex; target[Slot.gazeY.rawValue] += e.ey
            target[Slot.yaw.rawValue] += dir * h.yaw; target[Slot.pitch.rawValue] += h.pitch
        }
        switch mood {
        case .thinking:
            let p = Self.ponder
            add(p.beats, (t - since + offset * p.length).truncatingRemainder(dividingBy: p.length), 1)
        case .speaking: // a talking rhythm, smoothed by the eyes' spring
            let a = abs(sin(t * 10.5)) * 0.6 + abs(sin(t * 6.3 + 1)) * 0.4
            target[Slot.open.rawValue] = 0.15 + 0.75 * a
        case .rest:
            // Breathing, slow and small.
            target[Slot.scale.rawValue] *= 1 + 0.012 * sin(t * 1.7 + offset * 6)
            if let p = pointer {
                target[Slot.yaw.rawValue] += p.yaw; target[Slot.pitch.rawValue] += p.pitch
                target[Slot.gazeX.rawValue] += p.x; target[Slot.gazeY.rawValue] += p.y
                glanceDir = 0
            } else {
                if nextGlance == 0 { nextGlance = t + 3 + offset * 6 }
                if glanceDir == 0, t >= nextGlance {
                    glanceDir = random() < 0.5 ? -1 : 1; glanceAt = t
                    nextGlance = t + 7 + random() * 5
                }
                if glanceDir != 0 {
                    if t - glanceAt > Self.glance.length { glanceDir = 0 } else { add(Self.glance.beats, t - glanceAt, glanceDir) }
                }
            }
        default: break
        }
        for s in Slot.allCases {
            let i = s.rawValue
            Self.springs[i].step(&x[i], &v[i], to: target[i], dt: dt)
        }
        // Blinks: never while the eyes are happy arcs.
        if mood != .happy, t >= nextBlink {
            blinkAt = t
            nextBlink = FaceBlink.next(after: t, random(), random())
        }
        var p = FacePose.of(mood)
        p.gazeX = CGFloat(x[0]); p.gazeY = CGFloat(x[1]); p.open = CGFloat(max(0, x[2]))
        p.yaw = CGFloat(min(FaceSphere.maxYaw, max(-FaceSphere.maxYaw, x[3])))
        p.pitch = CGFloat(min(FaceSphere.maxPitch, max(-FaceSphere.maxPitch, x[4])))
        p.tilt = CGFloat(x[5]); p.eyeW = CGFloat(x[6]); p.eyeH = CGFloat(x[7]); p.eyeY = CGFloat(x[8])
        p.mouthW = CGFloat(x[9]); p.mouthY = CGFloat(x[10]); p.scale = CGFloat(x[11])
        p.smile = CGFloat(x[12]); p.arcs = CGFloat(min(1, max(0, x[13])))
        return (p, p.arcs > 0.5 ? 0 : FaceBlink.closed(t - blinkAt))
    }

    /// Where a resting face looks with the pointer `dx`, `dy` points from its middle (`size` across):
    /// nil beyond 2.5 sizes, else a gentle turn toward it (up to 20 degrees, nodding up to 8).
    public nonisolated static func gaze(dx: Double, dy: Double, size: Double) -> (yaw: Double, pitch: Double, x: Double, y: Double)? {
        let d = hypot(dx, dy)
        guard size > 0, d <= 2.5 * size else { return nil }
        let k = 1 / max(d, size / 3)
        let ux = dx * k, uy = dy * k
        return (ux * 20, -uy * 8, ux * 0.025, uy * (uy < 0 ? 0.026 : 0.022))
    }
}
