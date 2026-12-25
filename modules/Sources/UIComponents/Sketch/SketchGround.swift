//
//  SketchGround.swift
//
//  The blackboard or the sheet under every screen of a drawn theme.
//

import Generated
import SwiftUI

struct SketchGround: View {
    let sketch: Sketch

    var body: some View {
        ZStack(alignment: .topLeading) {
            StealthTheme.Colors.backgroundStart
            if !sketch.isPlain {
                if sketch.isChalk { picture("board") }
                tile(sketch.isChalk ? "dust" : "paper")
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
