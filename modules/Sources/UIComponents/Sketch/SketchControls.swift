//
//  SketchControls.swift
//
//  Switches and progress bars that the two drawn themes draw by hand.
//

import Generated
import SwiftUI

/// The system switch in the accent color, or a drawn track with a dot that fills when it is on.
public struct NighthawkToggleStyle: ToggleStyle {
    let showsLabel: Bool

    public func makeBody(configuration: Configuration) -> some View {
        DrawnOrPlain { sketch in
            HStack {
                if showsLabel {
                    configuration.label
                    Spacer(minLength: 8)
                }
                SketchSwitch(sketch: sketch, isOn: configuration.isOn)
            }
            .contentShape(Rectangle())
            .onTapGesture { configuration.isOn.toggle() }
            // VoiceOver and Voice Control get the system switch.
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
        } plain: {
            Toggle(configuration)
                .toggleStyle(SwitchToggleStyle(tint: Asset.Colors.Nighthawk.peach.color))
        }
    }
}

public extension ToggleStyle where Self == NighthawkToggleStyle {
    static var nighthawk: NighthawkToggleStyle { .nighthawk(showsLabel: true) }

    /// - Parameter showsLabel: False for a switch at the end of a row that brings its own label.
    static func nighthawk(showsLabel: Bool) -> NighthawkToggleStyle { NighthawkToggleStyle(showsLabel: showsLabel) }
}

private struct SketchSwitch: View {
    let sketch: Sketch
    let isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let accent = StealthTheme.Colors.primary
        Group {
            if isOn {
                SketchBox.loud(sketch, corner: 15, color: accent)
            } else {
                SketchBox(sketch: sketch, corner: 15, line: StealthTheme.Colors.textMuted)
            }
        }
        .frame(width: 50, height: 30)
        .overlay(alignment: isOn ? .trailing : .leading) {
            SketchDotView(sketch: sketch, color: isOn ? StealthTheme.Colors.onPrimary : StealthTheme.Colors.textMuted)
                .frame(width: isOn ? 21 : 16, height: isOn ? 21 : 16)
                .padding(.horizontal, isOn ? 4.5 : 7)
        }
        .animation(.easeInOut(duration: 0.16), value: isOn)
        .opacity(isEnabled ? 1 : 0.5)
    }
}

/// The system progress bar, or a thin line that a thick one runs along.
public struct NighthawkProgressBar: View {
    let value: Double

    public init(value: Double) {
        self.value = value
    }

    public var body: some View {
        DrawnOrPlain { sketch in
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    SketchStroke(sketch: sketch, figure: .rule(.horizontal), color: StealthTheme.Colors.border, width: 1.4)
                    SketchStroke(sketch: sketch, figure: .rule(.horizontal), color: StealthTheme.Colors.primary, width: 4)
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: proxy.size.width * min(max(value, 0), 1), height: 12)
                        }
                }
            }
            .frame(height: 6)
            .accessibilityRepresentation { ProgressView(value: value) }
        } plain: {
            ProgressView(value: value)
                .tint(Asset.Colors.Nighthawk.peach.color)
        }
    }
}
