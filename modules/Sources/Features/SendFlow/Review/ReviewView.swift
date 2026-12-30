//
//  ReviewView.swift
//
//
//  Created by Matthew Watt on 7/22/23.
//

import ComposableArchitecture
import Generated
import Models
import SwiftUI
import UIComponents

public struct ReviewView: View {
    @Bindable var store: StoreOf<Review>

    public var body: some View {
        ScrollView([.vertical]) {
            NighthawkHeading(title: L10n.Nighthawk.TransferTab.Review.title, compact: true)
                .padding(.bottom, 44)

            transactionSummary

            TransactionDetailsTable(
                lineItems: store.transactionLineItems(with: store.tokenName)
            )

            if store.syncMethod == .unifOmr {
                Text(L10n.Nighthawk.WalletCompanion.shieldedNote)
                    .caption(color: Asset.Colors.Nighthawk.parmaviolet.color)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 25)
                    .padding(.bottom, 12)
            }

            Button(
                store.tokenName == "DRK" ? L10n.Nighthawk.TransferTab.Review.send : L10n.General.send,
                action: { store.send(.sendDrkTapped) }
            )
            .buttonStyle(.nighthawkPrimary())
            .padding(.bottom, 28)
        }
        .showNighthawkBackButton(action: { store.send(.backButtonTapped) })
        .onAppear { store.send(.onAppear) }
        .applyNighthawkBackground()
        .alert(
            $store.scope(
                state: \.alert,
                action: \.alert
            )
        )
    }

    public init(store: StoreOf<Review>) {
        self.store = store
    }
}

// MARK: - Subviews
private extension ReviewView {
    var transactionSummary: some View {
        VStack {
            HStack(alignment: .center) {
                Group {
                    Text("\(store.drkAmount.decimalString())")
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)

                    Text(store.tokenName)
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                }
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 28))
            }

            if let (currency, price) = store.fiatConversion {
                Text(
                    L10n.Nighthawk.TransferTab.Send.around(
                        (price * store.drkAmount.decimalValue.doubleValue).currencyString,
                        currency.rawValue.uppercased()
                    )
                )
                .paragraphMedium()
            }
        }
    }
}

// MARK: - Transaction Line Items
private extension StoreOf<Review> {
    func transactionLineItems(with tokenName: String) -> [TransactionLineItem] {
        var result: [TransactionLineItem] = []
        if let memoStr = self.memo?.data, !memoStr.isEmpty {
            result.append(
                TransactionLineItem(
                    name: L10n.Nighthawk.TransactionDetails.memo,
                    value: memoStr,
                    isMemo: true
                )
            )
        }

        result.append(
            contentsOf: [
                TransactionLineItem(
                    name: L10n.Nighthawk.TransactionDetails.recipient,
                    value: L10n.Nighthawk.TransactionDetails.recipientShielded,
                    showBorder: false
                ),
                TransactionLineItem(
                    name: L10n.Nighthawk.TransactionDetails.address,
                    value: self.recipient
                )
            ]
        )

        let totalDisplay = tokenName == "DRK"
            ? "\(self.total.decimalString()) DRK"
            : "\(self.drkAmount.decimalString()) \(tokenName) + \(self.fee.decimalString()) DRK"
        let syncDisplay = self.syncMethod == .unknown ? L10n.Nighthawk.TransferTab.Review.notSynced : self.syncMethod.displayName

        result.append(
            contentsOf: [
                TransactionLineItem(
                    name: L10n.Nighthawk.TransferTab.Review.scheduledFee,
                    value: "\(self.fee.decimalString()) DRK"
                ),
                TransactionLineItem(
                    name: L10n.Nighthawk.TransferTab.Review.syncMethod,
                    value: syncDisplay
                ),
                TransactionLineItem(
                    name: L10n.Nighthawk.TransactionDetails.totalAmount,
                    value: totalDisplay
                )
            ]
        )

        return result
    }
}
