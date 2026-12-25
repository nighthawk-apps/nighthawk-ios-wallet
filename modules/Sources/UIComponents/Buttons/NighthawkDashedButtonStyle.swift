//
//  NighthawkDashedButtonStyle.swift
//
//
//  Created by Matthew Watt on 7/21/23.
//

import Generated
import SwiftUI

public struct NighthawkDashedButtonStyle: ButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        DashedButton(configuration: configuration)
            .foregroundColor(
                Asset.Colors.Nighthawk.peach.color.opacity(
                    configuration.isPressed ? 0.5 : 1.0
                )
            )
            .nighthawkBox(
                13,
                fill: Asset.Colors.Nighthawk.navy.color.opacity(
                    configuration.isPressed ? 0.5 : 1.0
                )
            )
    }

    struct DashedButton: View {
        let configuration: ButtonStyle.Configuration
        var body: some View {
            configuration.label
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14, relativeTo: .subheadline))
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color.opacity(configuration.isPressed ? 0.5 : 1.0))
                .frame(minHeight: 44)
                .padding(.horizontal, 25)
                .nighthawkBox(
                    13,
                    line: Asset.Colors.Nighthawk.peach.color.opacity(
                        configuration.isPressed ? 0.5 : 1.0
                    ),
                    dash: [4]
                )
        }
    }
}

public extension ButtonStyle where Self == NighthawkDashedButtonStyle {
    static func nighthawkDashed() -> NighthawkDashedButtonStyle { NighthawkDashedButtonStyle() }
}
