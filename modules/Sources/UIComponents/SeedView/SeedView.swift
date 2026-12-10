//
//  SeedGrid.swift
//
//
//  Created by Matthew Watt on 9/15/23.
//

import Generated
import Models
import SwiftUI
import Utils

public struct SeedView: View {
    let groups: [RecoveryPhrase.Group]
    let birthday: BlockHeight
    let forPdf: Bool

    public var body: some View {
        VStack {
            SeedGridView(groups: groups, forPdf: forPdf)
            SeedBirthdayView(birthday: birthday, forPdf: forPdf)
        }
    }

    public init(groups: [RecoveryPhrase.Group], birthday: BlockHeight, forPdf: Bool = false) {
        self.groups = groups
        self.birthday = birthday
        self.forPdf = forPdf
    }
}

struct SeedGridView: View {
    let groups: [RecoveryPhrase.Group]
    let forPdf: Bool

    private var entries: [(index: Int, word: String)] {
        groups.flatMap { group in
            group.words.enumerated().map { offset, word in
                (group.startIndex + offset, word.data)
            }
        }
    }

    var body: some View {
        let columns = [
            GridItem(.flexible(minimum: 0), spacing: 12, alignment: .leading),
            GridItem(.flexible(minimum: 0), spacing: 12, alignment: .leading)
        ]
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(entries, id: \.index) { entry in
                seedWord(index: entry.index, word: entry.word)
            }
        }
        .modify {
            if forPdf {
                $0
            } else {
                $0
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Asset.Colors.Nighthawk.darkNavy.color)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Asset.Colors.Nighthawk.steelBorder.color, lineWidth: 1)
                    )
            }
        }
        .padding(.bottom, 20)
    }

    init(groups: [RecoveryPhrase.Group], forPdf: Bool) {
        self.groups = groups
        self.forPdf = forPdf
    }

    private func seedWord(index: Int, word: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(index).")
                .paragraph(
                    color: forPdf
                        ? .black
                        : Asset.Colors.Nighthawk.parmaviolet.color
                )
                .fixedSize()

            Text(word)
                .paragraph(color: forPdf ? .black : Asset.Colors.Nighthawk.textHeader.color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .allowsTightening(true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SeedBirthdayView: View {
    let birthday: BlockHeight
    let forPdf: Bool

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            Group {
                Text(L10n.Nighthawk.Seed.walletHeight)
                    .paragraphMedium(
                        color: forPdf
                            ? .black
                            : Asset.Colors.Nighthawk.parmaviolet.color
                    )

                Text("\(birthday)")
                    .paragraphMedium(
                        color: forPdf
                            ? .black
                            : Asset.Colors.Nighthawk.textHeader.color
                    )
            }
            .lineSpacing(6)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 23)
    }

    init(birthday: BlockHeight, forPdf: Bool) {
        self.birthday = birthday
        self.forPdf = forPdf
    }
}
