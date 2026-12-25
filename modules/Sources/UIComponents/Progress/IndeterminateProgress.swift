//
//  IndeterminateProgress.swift
//  stealth
//
//  Created by Matthew Watt on 5/6/23.
//

import Generated
import SwiftUI

public struct IndeterminateProgress: View {
    private enum Constants {
        static let height: CGFloat = 4
        static let coverPercentage: CGFloat = 0.8
        static let minOffset: CGFloat = -2
        static let maxOffset = 1 / coverPercentage * abs(minOffset)
    }

    @State private var offset = Constants.minOffset
    @State private var scaleX = 1.0
    @CurrentSketch private var sketch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public var body: some View {
        if let sketch {
            drawnBar(sketch)
        } else {
            plainBar
        }
    }
}

// MARK: - Implementation
private extension IndeterminateProgress {
    var plainBar: some View {
        Rectangle()
            .foregroundColor(Asset.Colors.Nighthawk.peach.color.opacity(0.2))
            .frame(height: Constants.height)
            .overlay(
                GeometryReader { geometry in
                    rect(in: geometry.frame(in: .local))
                }
            )
    }

    /// A thin line that a short, thick stroke runs along. With reduced motion the stroke stands still.
    func drawnBar(_ sketch: Sketch) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                SketchStroke(sketch: sketch, figure: .rule(.horizontal), color: StealthTheme.Colors.border, width: 1.4)
                TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { timeline in
                    let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                    SketchStroke(
                        sketch: sketch,
                        figure: .rule(.horizontal),
                        color: StealthTheme.Colors.primary,
                        width: Constants.height
                    )
                    .frame(width: width * 0.4)
                    .offset(x: width * (reduceMotion ? 0.3 : turn * 1.4 - 0.4))
                }
            }
        }
        .frame(height: Constants.height)
        .clipped()
    }

    func rect(in rect: CGRect) -> some View {
        let width = rect.width * Constants.coverPercentage
        let bar = Rectangle()
            .frame(width: width)
            .scaleEffect(x: scaleX)
            .offset(x: width * offset)
            .onAppear {
                // Offset animation
                withAnimation(Animation.linear(duration: 1.5).repeatForever(autoreverses: false)) {
                    self.offset = Constants.maxOffset
                }

                // Scale animation
                withAnimation(Animation.linear(duration: 1).delay(0.5).repeatForever(autoreverses: true)) {
                    self.scaleX = 0.5
                }
            }
        return bar.foregroundColor(Asset.Colors.Nighthawk.peach.color)
    }
}
