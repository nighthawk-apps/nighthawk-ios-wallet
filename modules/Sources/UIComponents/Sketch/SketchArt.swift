//
//  SketchArt.swift
//
//  Drawings that take the place of an animation or a large icon in the two drawn themes.
//

import SwiftUI

/// The wing that carries a payment. It waits while the trail is drawn, stays when the
/// payment is sent, and drops when it failed. The text beside it says the same.
public struct PaymentArt: View {
    public enum Phase {
        case sending
        case sent
        case failed
    }

    /// Seconds for one trail, and the part of them after which it stands still.
    private static let again = 1.8
    private static let drawn = 0.85
    private static let once = 0.7

    let sketch: Sketch
    let phase: Phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDrawn = false

    public init(_ sketch: Sketch, phase: Phase) {
        self.sketch = sketch
        self.phase = phase
    }

    public var body: some View {
        Group {
            if !sketch.isPlain {
                drawing
            } else {
                symbol
            }
        }
        .accessibilityHidden(true)
    }

    /// High contrast has a system symbol in place of the drawing.
    @ViewBuilder
    private var symbol: some View {
        switch phase {
        case .sending:
            ProgressView()
                .controlSize(.large)
                .padding(40)
        case .sent:
            Image(systemName: "checkmark.circle")
                .font(.system(size: 88))
                .foregroundStyle(StealthTheme.Colors.primary)
        case .failed:
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 88))
                .foregroundStyle(StealthTheme.Colors.statusDanger)
        }
    }

    private var drawing: some View {
        ZStack {
            switch phase {
            case .failed:
                SketchPicture(sketch: sketch, name: "failed")
            case .sent:
                trail(share: isDrawn || reduceMotion ? 1 : 0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: Self.once)) { isDrawn = true }
                    }
                SketchPicture(sketch: sketch, name: "wing")
            case .sending:
                TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { timeline in
                    trail(share: reduceMotion ? 1 : Self.share(at: timeline.date))
                }
                SketchPicture(sketch: sketch, name: "wing")
            }
        }
    }

    private func trail(share: Double) -> some View {
        SketchPicture(sketch: sketch, name: "trail")
            .mask(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle().frame(width: proxy.size.width * share)
                }
            }
    }

    private static func share(at date: Date) -> Double {
        let turn = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: again) / again
        let part = min(turn / drawn, 1)
        return part * part * (3 - 2 * part)
    }
}

/// A large tick in a ring, when a wallet is back.
public struct SuccessArt: View {
    let sketch: Sketch

    public init(_ sketch: Sketch) {
        self.sketch = sketch
    }

    public var body: some View {
        ZStack {
            SketchStroke(sketch: sketch, figure: .ring, color: StealthTheme.Colors.statusSuccess, width: 5)
                .padding(4)
            SketchStroke(sketch: sketch, figure: .tick, color: StealthTheme.Colors.statusSuccess, width: 9)
                .padding(36)
        }
        .accessibilityHidden(true)
    }
}

/// Two wings that pass each other, for a chat with nobody in it yet.
public struct EmptyChatArt: View {
    let sketch: Sketch

    public init(_ sketch: Sketch) {
        self.sketch = sketch
    }

    public var body: some View {
        SketchPicture(sketch: sketch, name: "empty")
            .accessibilityHidden(true)
    }
}

private struct SketchPicture: View {
    let sketch: Sketch
    let name: String

    var body: some View {
        if let image = SketchFile.image(name, look: sketch.look) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        }
    }
}
