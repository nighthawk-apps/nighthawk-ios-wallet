//
//  UIView+Accessibility.swift
//  stealthTests
//
//  Helpers for driving SwiftUI views through the UIKit accessibility hierarchy.
//

import Darwin
import SwiftUI
import UIKit
import Vision
import XCTest

extension UIView {
    func findSubview(accessibilityIdentifier: String) -> UIView? {
        if self.accessibilityIdentifier == accessibilityIdentifier {
            return self
        }
        if let elements = accessibilityElements {
            for element in elements {
                if let view = element as? UIView,
                   let found = view.findSubview(accessibilityIdentifier: accessibilityIdentifier) {
                    return found
                }
            }
        }
        for subview in subviews {
            if let found = subview.findSubview(accessibilityIdentifier: accessibilityIdentifier) {
                return found
            }
        }
        return nil
    }

    func tapSubview(
        accessibilityIdentifier: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        guard let view = findSubview(accessibilityIdentifier: accessibilityIdentifier) else {
            XCTFail(
                "No view with accessibility identifier \(accessibilityIdentifier)",
                file: file,
                line: line
            )
            return
        }

        var target: UIView? = view
        while let current = target {
            if let control = current as? UIControl {
                control.sendActions(for: .touchUpInside)
                return
            }
            target = current.superview
        }

        XCTAssertTrue(
            view.accessibilityActivate(),
            "Failed to activate view with accessibility identifier \(accessibilityIdentifier)",
            file: file,
            line: line
        )
    }
}

/// One VoiceOver / automation node from a hosted SwiftUI tree.
struct HostedAccessibilityNode {
    let object: NSObject

    var label: String {
        if let existing = object.accessibilityLabel, !existing.isEmpty {
            return existing
        }
        if let uiLabel = object as? UILabel {
            return uiLabel.text ?? ""
        }
        return ""
    }

    /// Drawn string when this node is a UILabel. Nil for a combined SwiftUI button
    /// whose accessibility label can stay complete after the glyphs truncate.
    var drawnText: String? {
        (object as? UILabel)?.text
    }

    var identifier: String {
        if let identified = object as? UIAccessibilityIdentification {
            return identified.accessibilityIdentifier ?? ""
        }
        let selector = NSSelectorFromString("accessibilityIdentifier")
        guard object.responds(to: selector) else { return "" }
        return (object.value(forKey: "accessibilityIdentifier") as? String) ?? ""
    }

    var frameOnScreen: CGRect { object.accessibilityFrame }

    func frame(in root: UIView) -> CGRect {
        if let view = object as? UIView, view.window != nil || view.superview != nil {
            let converted = view.convert(view.bounds, to: root)
            if converted.width > 0, converted.height > 0 {
                return converted
            }
        }
        guard let window = root.window else { return frameOnScreen }
        let inWindow = window.convert(frameOnScreen, from: nil)
        return root.convert(inWindow, from: window)
    }
}

enum HomeViewTestHarness {
    @MainActor
    private static var retainedWindow: UIWindow?
    @MainActor
    private static var didEnableAutomation = false

    /// Host `view` in a scene-backed window, turn on the accessibility tree, and
    /// wait until SwiftUI has laid the hierarchy out.
    @MainActor
    static func host<Content: View>(
        _ view: Content,
        size: CGSize = CGSize(width: 393, height: 852),
        safeAreaInsets: UIEdgeInsets = .zero
    ) -> UIHostingController<Content> {
        enableAccessibilityAutomation()

        let hostingController = UIHostingController(rootView: view)
        hostingController.additionalSafeAreaInsets = safeAreaInsets
        hostingController.view.frame = CGRect(origin: .zero, size: size)
        hostingController.view.backgroundColor = .black

        let window = retainedWindow(for: size)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = hostingController
        window.isHidden = false
        window.makeKeyAndVisible()

        hostingController.beginAppearanceTransition(true, animated: false)
        hostingController.endAppearanceTransition()

        settle(hostingController.view, in: window)
        return hostingController
    }

    @MainActor
    static func nodes(in root: UIView) -> [HostedAccessibilityNode] {
        var collected: [HostedAccessibilityNode] = []
        var seen = Set<ObjectIdentifier>()
        collect(from: root, into: &collected, seen: &seen, depth: 0)
        return collected
    }

    @MainActor
    static func firstNode(
        in root: UIView,
        label: String,
        identifier: String? = nil
    ) -> HostedAccessibilityNode? {
        if let identifier {
            let identified = nodes(in: root).filter { $0.identifier == identifier }
            if let labeled = identified.first(where: { $0.label == label }) {
                return labeled
            }
            if let first = identified.first {
                return first
            }
        }
        let matches = nodes(in: root).filter { $0.label == label }
        // Prefer the tightest frame so a Text node wins over a combining Button.
        return matches.min { lhs, rhs in
            let left = lhs.frame(in: root)
            let right = rhs.frame(in: root)
            return left.width * left.height < right.width * right.height
        }
    }

    @MainActor
    static func firstNode(in root: UIView, identifier: String) -> HostedAccessibilityNode? {
        let matches = nodes(in: root).filter { $0.identifier == identifier }
        return matches.first { node in
            let frame = node.frame(in: root)
            return frame.width > 0 && frame.height > 0
        } ?? matches.first
    }

    /// Largest match, used for hit-target checks where the control is bigger than its icon.
    @MainActor
    static func controlNode(
        in root: UIView,
        label: String,
        identifier: String
    ) -> HostedAccessibilityNode? {
        if let identified = firstNode(in: root, identifier: identifier) {
            return identified
        }
        let matches = nodes(in: root).filter { $0.label == label }
        return matches.max { lhs, rhs in
            let left = lhs.frame(in: root)
            let right = rhs.frame(in: root)
            return left.width * left.height < right.width * right.height
        }
    }

    /// UILabels in the hosted tree. SwiftUI `Text` on this OS is often not a
    /// UILabel, so truncation checks also read the rendered pixels.
    @MainActor
    static func drawnLabels(in root: UIView) -> [UILabel] {
        var collected: [UILabel] = []
        collectLabels(from: root, into: &collected)
        return collected
    }

    /// Strings Vision reads from a snapshot of the hosted view. Accessibility
    /// labels stay complete after the glyphs truncate, so this is the drawn text.
    @MainActor
    static func recognizedText(in root: UIView) -> [String] {
        root.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(root.window?.screen.scale ?? 2, 2)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(bounds: root.bounds, format: format)
        let image = renderer.image { _ in
            root.drawHierarchy(in: root.bounds, afterScreenUpdates: true)
        }
        guard let cgImage = image.cgImage else { return [] }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first?.string
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }

    /// OCR a single hosted region, used when neighboring tab labels sit close
    /// enough that a full-screen read merges `Chat` and `Wallet`.
    @MainActor
    static func recognizedText(in root: UIView, crop: CGRect) -> [String] {
        let clipped = crop.intersection(root.bounds).integral
        guard clipped.width > 1, clipped.height > 1 else { return [] }
        root.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(root.window?.screen.scale ?? 2, 2)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(bounds: root.bounds, format: format)
        let image = renderer.image { _ in
            root.drawHierarchy(in: root.bounds, afterScreenUpdates: true)
        }
        guard let cgImage = image.cgImage else { return [] }
        let scale = image.scale
        let pixelCrop = CGRect(
            x: clipped.minX * scale,
            y: clipped.minY * scale,
            width: clipped.width * scale,
            height: clipped.height * scale
        ).integral
        guard let cropped = cgImage.cropping(to: pixelCrop) else { return [] }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: cropped, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first?.string
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }

    @MainActor
    static func labels(in root: UIView) -> [String] {
        nodes(in: root).compactMap { node in
            let label = node.label.trimmingCharacters(in: .whitespacesAndNewlines)
            return label.isEmpty ? nil : label
        }
    }

    @MainActor
    private static func collectLabels(from view: UIView, into collected: inout [UILabel]) {
        if let label = view as? UILabel {
            collected.append(label)
        }
        for subview in view.subviews {
            collectLabels(from: subview, into: &collected)
        }
    }

    @MainActor
    private static func retainedWindow(for size: CGSize) -> UIWindow {
        if let retainedWindow {
            retainedWindow.frame = CGRect(origin: .zero, size: size)
            return retainedWindow
        }

        let window: UIWindow
        if let scene = activeWindowScene() {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.frame = CGRect(origin: .zero, size: size)
        window.windowLevel = .normal + 1
        retainedWindow = window
        return window
    }

    @MainActor
    private static func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    @MainActor
    private static func settle(_ view: UIView, in window: UIWindow) {
        let deadline = Date().addingTimeInterval(1.0)
        repeat {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            view.setNeedsLayout()
            view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            if !nodes(in: view).filter({ !$0.label.isEmpty || !$0.identifier.isEmpty }).isEmpty {
                // Extra passes so Dynamic Type, safe-area readers, and frames settle.
                for _ in 0..<3 {
                    window.layoutIfNeeded()
                    view.layoutIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                }
                return
            }
        } while Date() < deadline
    }

    @MainActor
    private static func collect(
        from object: NSObject,
        into collected: inout [HostedAccessibilityNode],
        seen: inout Set<ObjectIdentifier>,
        depth: Int
    ) {
        guard depth < 80 else { return }
        let identity = ObjectIdentifier(object)
        guard seen.insert(identity).inserted else { return }

        collected.append(HostedAccessibilityNode(object: object))

        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let child = object.accessibilityElement(at: index) as? NSObject {
                    collect(from: child, into: &collected, seen: &seen, depth: depth + 1)
                }
            }
        }

        if let elements = object.accessibilityElements {
            for element in elements {
                if let child = element as? NSObject {
                    collect(from: child, into: &collected, seen: &seen, depth: depth + 1)
                }
            }
        }

        if let view = object as? UIView {
            for subview in view.subviews {
                collect(from: subview, into: &collected, seen: &seen, depth: depth + 1)
            }
        }
    }

    /// SwiftUI leaves its accessibility node tree empty until the same
    /// automation flag XCUITest uses is on. Tests only; never ship this.
    @MainActor
    private static func enableAccessibilityAutomation() {
        guard !didEnableAutomation else { return }
        didEnableAutomation = true

        typealias Getter = @convention(c) () -> Int32
        typealias Setter = @convention(c) (Int32) -> Void

        guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
              let getterSymbol = dlsym(library, "_AXSAutomationEnabled"),
              let setterSymbol = dlsym(library, "_AXSSetAutomationEnabled")
        else {
            return
        }

        let getter = unsafeBitCast(getterSymbol, to: Getter.self)
        let setter = unsafeBitCast(setterSymbol, to: Setter.self)
        if getter() == 0 {
            setter(1)
        }
    }
}
