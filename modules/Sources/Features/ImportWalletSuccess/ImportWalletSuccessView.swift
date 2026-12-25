//
//  ImportWalletSuccessView.swift
//  stealth
//
//  Created by Matthew Watt on 5/13/23.
//

import ComposableArchitecture
import Generated
import SwiftUI
import UIComponents
import Utils

public struct ImportWalletSuccessView: View {
    @Bindable var store: StoreOf<ImportWalletSuccess>

    public init(store: StoreOf<ImportWalletSuccess>) {
        self.store = store
    }

    public var body: some View {
        VStack {
            GeometryReader { geometry in
                VStack(spacing: geometry.size.height * 0.2) {
                    DrawnOrPlain { sketch in
                        SuccessArt(sketch)
                    } plain: {
                        LottieAnimation(
                            isPlaying: true,
                            filename: "lottie_success",
                            animationType: .playOnce
                        )
                    }
                    .frame(
                        width: geometry.size.width * 0.4,
                        height: geometry.size.width * 0.4
                    )

                    VStack(spacing: 16) {
                        Text(L10n.Nighthawk.ImportWalletSuccess.success)
                            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 24))

                        Button(L10n.Nighthawk.ImportWalletSuccess.viewWallet) {
                            store.send(.viewWalletTapped)
                        }
                        .buttonStyle(.nighthawkPrimary())
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .applyNighthawkBackground()
        .onAppear {
            store.send(.generateSuccessFeedback)
        }
    }
}
