import SwiftUI

/// The "AI Viewfinder" launch animation (about 1.9 s).
///
/// 1. A dark screen shows the "Spot It" wordmark (glyphs cut from the logo).
/// 2. Camera brackets snap around the word and a blue/green scan line sweeps it.
/// 3. "pot" and the last "t" fade out while S and I slide together: the brackets
///    lock onto "SI", which is the app icon.
/// 4. The brackets expand to the screen edges and the splash fades away,
///    revealing the report screen underneath.
///
/// With Reduce Motion on, it shows the SI mark briefly and fades.
struct SplashView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: Phase = .start
    @State private var scanAt: CGFloat = 0
    @State private var scanVisible = false

    enum Phase: Int, Comparable {
        case start, wordmark, scanning, locked, expanded, done
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }

    static let background = Color(red: 11 / 255, green: 18 / 255, blue: 32 / 255)
    static let civicBlue = Color(red: 0.24, green: 0.56, blue: 1.0)
    static let emerald = Color(red: 52 / 255, green: 199 / 255, blue: 125 / 255)

    // MARK: - Geometry (all in logo pixels: the logo PNG is 756 x 447)

    /// One letter of the wordmark. x0...x1 is its column in the logo; every
    /// glyph image spans the same rows (136...331), so they share a baseline.
    private struct Glyph: Identifiable {
        let id: String
        let x0: CGFloat
        let x1: CGFloat
        let keeps: Bool
        var width: CGFloat { x1 - x0 }
        var midX: CGFloat { (x0 + x1) / 2 }
    }

    private static let glyphs: [Glyph] = [
        Glyph(id: "SplashS", x0: 54, x1: 161, keeps: true),
        Glyph(id: "SplashP", x0: 183, x1: 286, keeps: false),
        Glyph(id: "SplashTarget", x0: 275, x1: 428, keeps: false),
        Glyph(id: "SplashT1", x0: 436, x1: 514, keeps: false),
        Glyph(id: "SplashI", x0: 580, x1: 608, keeps: true),
        Glyph(id: "SplashT2", x0: 629, x1: 706, keeps: false),
    ]
    private static let glyphHeight: CGFloat = 195          // rows 136...331
    private static let wordMidX: CGFloat = 380             // middle of S...t
    private static let wordSpan: CGFloat = 652             // 54...706
    /// The S and I ink sits 15 px above the middle of the glyph box (the p hangs below).
    private static let capLift: CGFloat = 15
    /// How much bigger "SI" gets once the brackets lock on.
    private static let lockScale: CGFloat = 1.35
    /// Gap between S and I when locked.
    private static let lockGap: CGFloat = 34
    private static let strokeWidth: CGFloat = 7.5

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let k = min(size.width * 0.82 / Self.wordSpan, size.height * 0.5 / Self.glyphHeight, 0.9)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let reticle = reticleRect(in: size, center: center, k: k)

            ZStack {
                Self.background
                    .opacity(phase < .expanded ? 1 : 0)

                ForEach(Self.glyphs) { glyph in
                    glyphView(glyph, center: center, k: k)
                }

                ViewfinderCorners(length: cornerLength(in: size, k: k))
                    .stroke(.white, style: StrokeStyle(lineWidth: Self.strokeWidth * k * (phase >= .locked ? Self.lockScale : 1),
                                                       lineCap: .round, lineJoin: .round))
                    .frame(width: reticle.width, height: reticle.height)
                    .position(x: reticle.midX, y: reticle.midY)
                    .scaleEffect(phase < .scanning ? 1.35 : 1)
                    .opacity(phase >= .scanning && phase < .done ? 1 : 0)

                scanLine(in: reticle)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(phase < .expanded)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spot It")
        .task { await run() }
    }

    // MARK: - Pieces

    private func glyphView(_ glyph: Glyph, center: CGPoint, k: CGFloat) -> some View {
        let locked = phase >= .locked
        let scale = locked ? k * Self.lockScale : k
        let x: CGFloat
        let y: CGFloat
        if locked && glyph.keeps {
            // Lay S and I out side by side, centred on screen.
            let s = Self.glyphs[0], i = Self.glyphs[4]
            let total = s.width + Self.lockGap + i.width
            let left = -total / 2
            let mid = glyph.id == "SplashS" ? left + s.width / 2 : left + s.width + Self.lockGap + i.width / 2
            x = center.x + mid * scale
            y = center.y + Self.capLift * scale
        } else {
            x = center.x + (glyph.midX - Self.wordMidX) * k
            y = center.y
        }
        let tint: Color = glyph.id == "SplashI" ? Self.emerald : .white
        let visible: Bool = {
            switch phase {
            case .start: return false
            case .wordmark, .scanning: return true
            case .locked: return glyph.keeps
            case .expanded, .done: return false
            }
        }()
        return Image(glyph.id)
            .renderingMode(.template)
            .resizable()
            .foregroundStyle(tint)
            .frame(width: glyph.width * scale, height: Self.glyphHeight * scale)
            .scaleEffect(phase >= .expanded ? 1.25 : (locked && !glyph.keeps ? 0.8 : 1))
            .blur(radius: locked && !glyph.keeps ? 6 : 0)
            .opacity(visible ? 1 : 0)
            .position(x: x, y: y)
    }

    @ViewBuilder
    private func scanLine(in rect: CGRect) -> some View {
        let inset = rect.height * 0.12
        let y = rect.minY + inset + scanAt * (rect.height - 2 * inset)
        LinearGradient(colors: [.clear, Self.civicBlue, Self.emerald, .clear],
                       startPoint: .leading, endPoint: .trailing)
            .frame(width: rect.width * 0.92, height: 3)
            .shadow(color: Self.emerald.opacity(0.9), radius: 8)
            .shadow(color: Self.civicBlue.opacity(0.6), radius: 16)
            .position(x: rect.midX, y: y)
            .opacity(scanVisible ? 1 : 0)
    }

    private func reticleRect(in size: CGSize, center: CGPoint, k: CGFloat) -> CGRect {
        switch phase {
        case .start, .wordmark, .scanning:
            // The logo's own brackets: x 12...744, y 24...434.
            let w = 732 * k, h = 410 * k
            return CGRect(x: center.x + (378 - Self.wordMidX) * k - w / 2,
                          y: center.y + (229 - 233.5) * k - h / 2, width: w, height: h)
        case .locked:
            // Tight around S + I with 40 px of air.
            let s = k * Self.lockScale
            let w = (107 + Self.lockGap + 28 + 80) * s, h = (143 + 80) * s
            return CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        case .expanded, .done:
            let inset: CGFloat = 14
            return CGRect(x: inset, y: inset, width: size.width - 2 * inset, height: size.height - 2 * inset)
        }
    }

    private func cornerLength(in size: CGSize, k: CGFloat) -> CGFloat {
        switch phase {
        case .start, .wordmark, .scanning: return 133 * k
        case .locked: return 62 * k * Self.lockScale
        case .expanded, .done: return max(44, 133 * k)
        }
    }

    // MARK: - Timeline

    @MainActor
    private func run() async {
        if reduceMotion {
            phase = .locked
            try? await Task.sleep(for: .seconds(0.7))
            withAnimation(.easeOut(duration: 0.3)) { phase = .done }
            try? await Task.sleep(for: .seconds(0.3))
            onFinished()
            return
        }

        withAnimation(.easeOut(duration: 0.25)) { phase = .wordmark }
        try? await Task.sleep(for: .seconds(0.25))

        // Brackets snap on; the scan line sweeps down, up, down.
        withAnimation(.spring(response: 0.28, dampingFraction: 0.6)) { phase = .scanning }
        withAnimation(.easeIn(duration: 0.08)) { scanVisible = true }
        withAnimation(.easeInOut(duration: 0.2).repeatCount(3, autoreverses: true)) { scanAt = 1 }
        try? await Task.sleep(for: .seconds(0.6))

        // Lock onto SI.
        withAnimation(.easeOut(duration: 0.12)) { scanVisible = false }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { phase = .locked }
        try? await Task.sleep(for: .seconds(0.55))

        // Brackets fly out to the screen edges and the camera screen shows through.
        withAnimation(.easeIn(duration: 0.35)) { phase = .expanded }
        try? await Task.sleep(for: .seconds(0.35))
        withAnimation(.easeOut(duration: 0.2)) { phase = .done }
        try? await Task.sleep(for: .seconds(0.2))
        onFinished()
    }
}

/// Four L-shaped camera-viewfinder corners filling the shape's frame.
struct ViewfinderCorners: Shape {
    var length: CGFloat

    var animatableData: CGFloat {
        get { length }
        set { length = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let l = min(length, rect.width / 2, rect.height / 2)
        var p = Path()
        // top left
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))
        // top right
        p.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))
        // bottom right
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))
        // bottom left
        p.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))
        return p
    }
}

#Preview {
    SplashView {}
}
