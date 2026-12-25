//
//  RadioSelectionList.swift
//
//
//  Created by Matthew Watt on 8/3/23.
//

import Generated
import SwiftUI

public struct RadioSelectionList<Option: Identifiable & Hashable, OptionContent: View>: View {
    let options: [Option]
    let selection: Binding<Option>
    let optionContent: (Option) -> OptionContent

    public init(
        options: [Option],
        selection: Binding<Option>,
        optionContent: @escaping (Option) -> OptionContent
    ) {
        self.options = options
        self.selection = selection
        self.optionContent = optionContent
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(options) { option in
                Button(action: { selection.wrappedValue = option }) {
                    HStack(alignment: .center, spacing: 14) {
                        RadioMark(isPicked: option == selection.wrappedValue)

                        optionContent(option)

                        Spacer()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// The mark of one choice in a list where one is picked.
public struct RadioMark: View {
    let isPicked: Bool

    public init(isPicked: Bool) {
        self.isPicked = isPicked
    }

    public var body: some View {
        DrawnOrPlain { sketch in
            ZStack {
                SketchStroke(
                    sketch: sketch,
                    figure: .ring,
                    color: isPicked ? Asset.Colors.Nighthawk.peach.color : Asset.Colors.Nighthawk.parmaviolet.color,
                    width: 2
                )
                .frame(width: 19, height: 19)

                if isPicked {
                    SketchDotView(sketch: sketch, color: Asset.Colors.Nighthawk.peach.color)
                        .frame(width: 10, height: 10)
                }
            }
        } plain: {
            ZStack {
                Circle()
                    .stroke(Asset.Colors.Nighthawk.peach.color, lineWidth: 2)
                    .frame(width: 20, height: 20)

                if isPicked {
                    Circle()
                        .fill(Asset.Colors.Nighthawk.peach.color)
                        .frame(width: 10, height: 10)
                }
            }
        }
        .frame(width: 24, height: 24, alignment: .center)
    }
}
