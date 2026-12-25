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

    private var faintStreet: some View {
        GeometryReader { proxy in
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

/// The street, scaled until it covers the screen.
private struct SketchStreet: View {
    let sketch: Sketch

    var body: some View {
        GeometryReader { proxy in
            if let image = SketchFile.image("street", look: sketch.look) {
                let size = proxy.size
                let scale = max(size.width / image.size.width, size.height / image.size.height)
                // Phones show it from the top. A wide window skips the empty sky, so that the sun is in it.
                let sky = size.width > size.height ? image.size.height * scale * 0.1 : 0
                Image(uiImage: image)
                    .resizable()
                    .frame(width: image.size.width * scale, height: image.size.height * scale)
                    .offset(x: (size.width - image.size.width * scale) / 2, y: -sky)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .clipped()
            }
        }
    }
}
