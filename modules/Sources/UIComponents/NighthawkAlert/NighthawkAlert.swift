//
//  NighthawkAlert.swift
//
//
//  Created by Matthew Watt on 9/8/23.
//

import ComposableArchitecture
import Generated
import SwiftUI

struct NighthawkAlertModifier<NighthawkAlertContent: View>: ViewModifier {
    @Binding var isActive: Bool
    let content: () -> NighthawkAlertContent

    func body(content: Content) -> some View {
        ZStack {
            content

            if self.isActive {
                Rectangle()
                    .fill(Color.black.opacity(0.4))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onTapGesture {
                        withAnimation {
                            self.isActive = false
                        }
                    }
                    .zIndex(1)
                    .transition(.opacity)
                    .ignoresSafeArea()

                self.content()
                    .frame(maxWidth: .infinity)
                    .padding()
                    .nighthawkBox(
                        10,
                        fill: Asset.Colors.Nighthawk.darkNavy.color,
                        line: Asset.Colors.Nighthawk.steelBorder.color
                    )
                    .padding(24)
                    .padding(.bottom)
                    .zIndex(2)
                    .transition(.scale)
            }
        }
    }
}
