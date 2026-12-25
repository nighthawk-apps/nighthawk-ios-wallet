//
//  TransactionRowView.swift
//  stealth
//
//  Created by Matthew Watt on 5/18/23.
//

import Generated
import Models
import SwiftUI
import Utils

public struct TransactionRowView: View {
    let transaction: TransactionState
    let showAmount: Bool
    let tokenName: String
    let fiatConversion: (NighthawkSetting.FiatCurrency, Double)?

    public init(
        transaction: TransactionState,
        showAmount: Bool = false,
        tokenName: String,
        fiatConversion: (NighthawkSetting.FiatCurrency, Double)?
    ) {
        self.transaction = transaction
        self.showAmount = showAmount
        self.tokenName = tokenName
        self.fiatConversion = fiatConversion
    }

    @CurrentSketch private var sketch

    public var body: some View {
        HStack(alignment: .center) {
            icon
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .frame(width: 24, height: 24)
                .foregroundColor(sketch == nil ? Asset.Colors.Nighthawk.textHeader.color : directionColor)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(operationTitle)
                        .foregroundColor(sketch == nil ? Asset.Colors.Nighthawk.peach.color : directionColor)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))

                    if transaction.textMemo != nil {
                        Asset.Assets.Icons.Nighthawk.memo.image
                            .resizable()
                            .renderingMode(.template)
                            .frame(width: 16, height: 16)
                            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    }
                }

                Text("\(transaction.date?.asHumanReadable() ?? "---")")
                    .caption()
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 5) {
                if showAmount {
                    Text(L10n.balance(transaction.drkAmount.decimalString(), tokenName))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))

                    if let (currency, price) = fiatConversion {
                        Text(
                            L10n.balance(
                                (price * transaction.drkAmount.decimalValue.doubleValue).currencyString,
                                currency.rawValue.uppercased()
                            )
                        )
                        .caption()
                    }
                } else {
                    Text(L10n.balance("---", tokenName))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))

                    if let (currency, _) = fiatConversion {
                        Text(L10n.balance("---", currency.rawValue.uppercased()))
                            .caption()
                    }
                }
            }
        }
        .padding(.vertical)
    }
}

extension TransactionRowView {
    var operationTitle: String {
        switch transaction.status {
        case .paid:
            return L10n.Nighthawk.Transaction.sent
        case .received:
            return L10n.Nighthawk.Transaction.received
        case .failed:
            return L10n.Nighthawk.Transaction.failed
        case .sending:
            return L10n.Nighthawk.Transaction.sending
        case .receiving:
            return L10n.Nighthawk.Transaction.receiving
        }
    }

    /// The two drawn themes show in and out in two colors. The arrow and the title say it too.
    var directionColor: Color {
        switch transaction.status {
        case .paid, .sending:
            return Asset.Colors.Nighthawk.peach.color
        case .received, .receiving:
            return StealthTheme.Colors.statusSuccess
        case .failed:
            return StealthTheme.Colors.statusDanger
        }
    }

    var icon: Image {
        switch transaction.status {
        case .paid, .sending:
            return Asset.Assets.Icons.Nighthawk.sent.image
        case .received, .receiving:
            return Asset.Assets.Icons.Nighthawk.received.image
        case .failed:
            return Asset.Assets.Icons.Nighthawk.failed.image
        }
    }
}
