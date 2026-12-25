//
//  NighthawkPrimaryButtonStyle.swift
//  stealth
//
//  Created by Matthew Watt on 3/22/23.
//

import Generated
import SwiftUI

public struct NighthawkPrimaryButtonStyle: ButtonStyle {
    let width: CGFloat?
    let backgroundColor: Color
    let foregroundColor: Color

    init(
        width: CGFloat? = nil,
        backgroundColor: Color,
        foregroundColor: Color
    ) {
        self.width = width
        self.backgroundColor = backgroundColor
        self.foregroundColor = foregroundColor
    }

    public func makeBody(configuration: Configuration) -> some View {
        PrimaryButton(
            configuration: configuration,
            width: width,
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor
        )
    }

    struct PrimaryButton: View {
        let configuration: ButtonStyle.Configuration
        let width: CGFloat?
        let backgroundColor: Color
        let foregroundColor: Color
        @Environment(\.isEnabled) private var isEnabled: Bool
        @CurrentSketch private var sketch
        var body: some View {
            configuration.label
                .modify {
                    if let width {
                        $0.frame(width: width)
                    } else {
                        $0
                    }
                }
                .textCase(.uppercase)
                .font(.custom(FontFamily.SourceSans3.medium.name, size: 14, relativeTo: .subheadline))
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .foregroundColor(isEnabled ? foregroundColor : Asset.Colors.Nighthawk.parmaviolet.color)
                .modify {
                    if let sketch {
                        $0.background { face(sketch).opacity(configuration.isPressed ? 0.5 : 1.0) }
                    } else {
                        $0
                            .background(
                                (
                                    isEnabled ? backgroundColor : Asset.Colors.Nighthawk.navy.color
                                ).opacity(configuration.isPressed ? 0.5 : 1.0)
                            )
                            .cornerRadius(8)
                    }
                }
        }

        private func face(_ sketch: Sketch) -> SketchBox {
            isEnabled
                ? .loud(sketch, color: backgroundColor)
                : SketchBox(
                    sketch: sketch,
                    ground: Asset.Colors.Nighthawk.navy.color,
                    line: Asset.Colors.Nighthawk.steelBorderMuted.color
                )
        }
    }
}

public extension ButtonStyle where Self == NighthawkPrimaryButtonStyle {
    static func nighthawkPrimary(
        width: CGFloat? = nil,
        backgroundColor: Color = StealthTheme.Colors.primary,
        foregroundColor: Color = StealthTheme.Colors.onPrimary
    ) -> NighthawkPrimaryButtonStyle {
        NighthawkPrimaryButtonStyle(
            width: width,
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor
        )
    }
}
