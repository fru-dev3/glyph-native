import GlyphCapture
import SwiftUI

/// Glyph Native's night (GlyphCore's `GlyphScene`): the launcher is the hero, a grid of four app
/// tiles on the hill with one place open, and an app dropping into it every 3.6 s, the way an
/// install lands. The family's apps peek over the cloud. Shared by the Mac and the iPhone.
public struct NativeScene: View {
    public init() {}
    public var body: some View {
        GlyphScene { t in
            NativeLauncherHero(t: t)
        } figures: {
            ForEach(0..<3, id: \.self) { i in NativeTileFigure(mark: i).rotationEffect(.degrees([-8, 3, 10][i])) }
        }
    }
}

/// An app tile: a cream rounded square with one green shape in it (a circle, a square, a bar).
struct NativeTileFigure: View {
    var mark = 0
    var size: CGFloat = 27
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(GlyphNight.cream)
            .overlay {
                switch mark % 3 {
                case 0: Circle().fill(Color.officeGreen).frame(width: size * 0.42, height: size * 0.42)
                case 1: RoundedRectangle(cornerRadius: 2).fill(Color.officeGreen).frame(width: size * 0.4, height: size * 0.4)
                default: Capsule().fill(Color.officeGreen).frame(width: size * 0.5, height: size * 0.16)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

/// The launcher: four places on a dark plate, three filled, and the fourth taking an app that
/// falls in from the sky, its place lighting green as it lands.
struct NativeLauncherHero: View {
    let t: Double
    var body: some View {
        let phase = (t / 3.6).truncatingRemainder(dividingBy: 1)
        // Still (t == 0): the app caught on its way down, so the picture still tells the story.
        let p = t == 0 ? 0.5 : min(1, phase / 0.7)
        let landed = t == 0 ? 0 : max(0, 1 - abs(phase - 0.78) * 5)
        let tile: CGFloat = 18, gap: CGFloat = 5
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(white: 0.17))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color(white: 0.56), lineWidth: 1))
                .overlay {
                    VStack(spacing: gap) {
                        HStack(spacing: gap) { NativeTileFigure(mark: 0, size: tile); NativeTileFigure(mark: 1, size: tile) }
                        HStack(spacing: gap) {
                            NativeTileFigure(mark: 2, size: tile)
                            RoundedRectangle(cornerRadius: tile * 0.24, style: .continuous)
                                .strokeBorder(Color.officeGreen, style: StrokeStyle(lineWidth: 1.4, dash: [3, 2]))
                                .background(RoundedRectangle(cornerRadius: tile * 0.24, style: .continuous).fill(Color.officeGreen.opacity(0.35 * landed)))
                                .shadow(color: Color.officeGreen.opacity(landed), radius: 6)
                                .frame(width: tile, height: tile)
                        }
                    }
                }
                .frame(width: 2 * tile + gap + 14, height: 2 * tile + gap + 14)
            // The app on its way in, over the open place (bottom right of the plate).
            NativeTileFigure(mark: 1, size: tile)
                .offset(x: (tile + gap) / 2, y: -7 - (1 - CGFloat(p)) * 46)
                .opacity(t == 0 ? 1 : (phase < 0.08 ? phase / 0.08 : (phase > 0.72 ? 0 : 1)))
        }
        .frame(width: 90, height: 96, alignment: .bottom)
    }
}
