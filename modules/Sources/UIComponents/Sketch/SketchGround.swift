//
//  SketchGround.swift
//
//  The blackboard or the sheet under every screen of a drawn theme, and the street on it.
//

import Generated
import SwiftUI

/// What the ground behind a screen shows in the two drawn themes.
public enum SketchScene {
    case bare
    /// The street with its signs, behind the opening screens.
    case street
    /// The top of the street, faint, so that a screen can be read over it.
    case faintStreet
}

struct SketchGround: View {
    /// Set this to false to keep the ground behind the wallet bare.
    private static let isStreetBehindWallet = true

    let sketch: Sketch
    var scene: SketchScene = .bare

    var body: some View {
        ZStack(alignment: .topLeading) {
            StealthTheme.Colors.backgroundStart
            if !sketch.isPlain {
                if sketch.isChalk { picture("board") }
                tile(sketch.isChalk ? "dust" : "paper")
                switch scene {
                case .bare:
                    EmptyView()
                case .street:
                    SketchStreet(sketch: sketch)
                case .faintStreet:
                    if Self.isStreetBehindWallet { faintStreet }
                }
            }
        }
    }

    /// Phones have the top of the street in a corner. A wider window has all of it.
    private var faintStreet: some View {
        GeometryReader { proxy in
            if SketchStreetFit(window: proxy.size).isWideWindow {
                SketchStreet(sketch: sketch)
                    .opacity(0.15)
            } else {
                picture("street-top")
                    .frame(width: proxy.size.height * 0.46, height: proxy.size.height * 0.46)
                    .mask {
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .opacity(0.15)
            }
        }
    }

    @ViewBuilder
    private func picture(_ name: String) -> some View {
        if let image = SketchFile.image(name, look: sketch.look) {
            Image(uiImage: image).resizable()
        }
    }

    @ViewBuilder
    private func tile(_ name: String) -> some View {
        if let image = SketchFile.image(name, look: sketch.look) {
            Rectangle().fill(ImagePaint(image: Image(uiImage: image)))
        }
    }
}

/// How the street covers a window. Same rules as `SketchStage.kt` on Android.
struct SketchStreetFit {
    let window: CGSize

    private var shape: CGFloat { window.height > 0 ? window.width / window.height : 0 }

    /// Phones are narrower than this, tablets and unfolded phones are wider.
    var isWideWindow: Bool { shape >= 0.6 }

    /// From here on the wide drawing loses less than the tall one.
    var drawing: String { shape >= 0.82 ? "street-wide" : "street" }

    /// Where a drawing of `size` goes so that it covers the window.
    func frame(for size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let scale = max(window.width / size.width, window.height / size.height)
        let scaled = CGSize(width: size.width * scale, height: size.height * scale)
        // The sun, the wing and most signs are on the right of the wide drawing, so the left side is cut.
        let side: CGFloat = drawing == "street-wide" ? 1 : 0.5
        // Phones show the street from the top. Else a part of the cut comes off the empty sky.
        let sky: CGFloat = isWideWindow ? 0.15 : 0
        return CGRect(
            origin: CGPoint(x: (window.width - scaled.width) * side, y: (window.height - scaled.height) * sky),
            size: scaled
        )
    }
}

/// The street, scaled until it covers the screen.
private struct SketchStreet: View {
    let sketch: Sketch

    var body: some View {
        GeometryReader { proxy in
            let fit = SketchStreetFit(window: proxy.size)
            if let image = SketchFile.image(fit.drawing, look: sketch.look) {
                let frame = fit.frame(for: image.size)
                Image(uiImage: image)
                    .resizable()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    .clipped()
            }
        }
        // The drawing has writing on it, so it does not flip in Arabic.
        .environment(\.layoutDirection, .leftToRight)
    }
}
