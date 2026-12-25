//
//  SendingView.swift
//
//
//  Created by Matthew Watt on 8/1/23.
//

import Generated
import SwiftUI
import UIComponents
import Utils

public struct SendingView: View {
    public var body: some View {
        VStack {
            GeometryReader { geometry in
                VStack {
                    NighthawkHeading(title: L10n.Nighthawk.TransferTab.Sending.title)
                        .padding(.bottom, 44)

                    DrawnOrPlain { sketch in
                        PaymentArt(sketch, phase: .sending)
                            .frame(width: min(geometry.size.width * 0.9, 420))
                    } plain: {
                        LottieAnimation(
                            isPlaying: true,
                            filename: "lottie_sending",
                            animationType: .circularLoop
                        )
                        .frame(
                            width: geometry.size.width * 0.9
                        )
                        .aspectRatio(16 / 9, contentMode: .fit)
                    }

                    Spacer()
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .applyNighthawkBackground()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .interactiveDismissDisabled()
    }

    public init() {}
}
