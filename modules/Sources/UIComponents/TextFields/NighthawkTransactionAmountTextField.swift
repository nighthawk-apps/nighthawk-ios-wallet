//
//  NighthawkTransactionAmountTextField.swift
//
//
//  Created by Matthew Watt on 7/19/23.
//

import Generated
import Models
import SwiftUI
import Utils

public struct NighthawkTransactionAmountTextField: UIViewRepresentable {
    private var text: Binding<String>
    private let tokenName: String
    private let decimalSeparator: String

    /// `text` has a dot as decimal separator in every region. The field shows and
    /// takes `decimalSeparator`.
    public init(
        text: Binding<String>,
        tokenName: String,
        decimalSeparator: String = Locale.current.decimalSeparator ?? "."
    ) {
        self.text = text
        self.tokenName = tokenName
        self.decimalSeparator = decimalSeparator
    }

    public func makeUIView(context: Context) -> DrkAmountRenderingView {
        let view = DrkAmountRenderingView(tokenName: tokenName, decimalSeparator: decimalSeparator)
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.textColor = Asset.Colors.Nighthawk.textHeader.labelColor
        view.font = FontFamily.PulpDisplay.medium.font(size: 28)
        view.textAlignment = .center
        view.setContentHuggingPriority(.defaultHigh, for: .vertical)
        view.isUserInteractionEnabled = true
        view.becomeFirstResponder()
        return view
    }

    public func updateUIView(_ uiView: DrkAmountRenderingView, context: Context) {
        uiView.input = text.wrappedValue.replacingOccurrences(of: ".", with: decimalSeparator)
    }

    public class Coordinator: NSObject, DrkAmountRenderingViewDelegate {
        var parent: NighthawkTransactionAmountTextField

        init(_ parent: NighthawkTransactionAmountTextField) {
            self.parent = parent
        }

        public func textDidChange(_ text: String) {
            parent.text.wrappedValue = text.replacingOccurrences(of: parent.decimalSeparator, with: ".")
        }
    }

    public func makeCoordinator() -> Coordinator { Coordinator(self) }
}

protocol DrkAmountRenderingViewDelegate: AnyObject {
    func textDidChange(_ text: String)
}

public class DrkAmountRenderingView: UILabel {
    weak var delegate: DrkAmountRenderingViewDelegate?

    var input: String = "0" {
        didSet {
            text = "\(input) \(tokenName)"
            set(color: Asset.Colors.Nighthawk.peach.labelColor, on: [tokenName])
        }
    }

    private let tokenName: String
    private let decimalSeparator: String

    required init(tokenName: String, decimalSeparator: String) {
        self.tokenName = tokenName
        self.decimalSeparator = decimalSeparator
        super.init(frame: .zero)
        let tap = UITapGestureRecognizer()
        tap.addTarget(self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) {
        fatalError("init?(coder:) has not been implemented")
    }

    @objc private func handleTap() {
        becomeFirstResponder()
    }
}

// MARK: - UIKeyInput, UITextInputTraits, UIResponder
extension DrkAmountRenderingView: UIKeyInput, UITextInputTraits {
    public override var canBecomeFirstResponder: Bool { true }

    public var hasText: Bool { input.isEmpty == false }

    public var keyboardType: UIKeyboardType {
        get { .decimalPad }
        set { _ = newValue }
    }

    public func insertText(_ text: String) {
        guard text.count == 1 && fractionalPlaces < 8 else { return }

        if text.isWholeNumber {
            change(to: input == "0" ? text : "\(input)\(text)")
        } else if text == decimalSeparator && !input.contains(decimalSeparator) {
            change(to: "\(input)\(decimalSeparator)")
        }
    }

    public func deleteBackward() {
        guard input.count > 1 else {
            change(to: "0")
            return
        }

        change(to: String(input.dropLast()))
    }
}

// MARK: - Private implementation
private extension DrkAmountRenderingView {
    /// SwiftUI hands the new value back with the next screen update. A key that
    /// comes before that must build on this one, or the amount loses a digit.
    func change(to newInput: String) {
        input = newInput
        delegate?.textDidChange(newInput)
    }

    var fractionalPlaces: Int {
        let parts = input.split(separator: decimalSeparator)
        if parts.count < 2 {
            return 0
        }

        return parts[1].count
    }
}

private extension ColorAsset {
    /// The asset catalog doesn't know the colors of the two drawn themes.
    var labelColor: UIColor {
        NighthawkThemeController.currentTheme.drawnLook == nil ? systemColor : UIColor(color)
    }
}

private extension UILabel {
    func set(color: UIColor, on substrings: [String]) {
        guard let text = self.text else {
            return
        }

        // Calculates the ranges of the substrings that needs the color change
        let ranges = substrings.map { substring -> NSRange in
            return (text as NSString).range(of: substring)
        }

        // Creates an attributed string and adds the color atrribute for each range
        let styledText = NSMutableAttributedString(string: text)

        for range in ranges {
            styledText.addAttribute(.foregroundColor, value: color, range: range)
        }

        // Sets the attributed text to the label
        attributedText = styledText
    }
}
