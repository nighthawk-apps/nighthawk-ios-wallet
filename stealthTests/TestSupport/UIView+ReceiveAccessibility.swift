//
//  UIView+ReceiveAccessibility.swift
//  stealthTests
//
//  Receive / secret UX helpers. Kept out of UIView+Accessibility.swift so
//  this branch does not collide with other a11y test-support edits.
//

import Darwin
import SwiftUI
import UIKit
import XCTest

extension NSObject {
    /// Depth-first search of this object, its accessibility children, and UIKit subviews.
    func findReceiveAccessibilityObject(identifier: String) -> NSObject? {
        var visited = Set<ObjectIdentifier>()
        return findReceiveAccessibilityObject(identifier: identifier, visited: &visited)
    }

    fileprivate func findReceiveAccessibilityObject(
        identifier: String,
        visited: inout Set<ObjectIdentifier>
    ) -> NSObject? {
        let objectID = ObjectIdentifier(self)
        if visited.contains(objectID) {
            return nil
        }
        visited.insert(objectID)

        if resolvedReceiveAccessibilityIdentifier == identifier {
            return self
        }

        let childCount = accessibilityElementCount()
        if childCount != NSNotFound, childCount > 0 {
            for index in 0..<childCount {
                guard let child = accessibilityElement(at: index) as? NSObject else { continue }
                if let found = child.findReceiveAccessibilityObject(
                    identifier: identifier,
                    visited: &visited
                ) {
                    return found
                }
            }
        }

        if let elements = accessibilityElements {
            for element in elements {
                guard let child = element as? NSObject else { continue }
                if let found = child.findReceiveAccessibilityObject(
                    identifier: identifier,
                    visited: &visited
                ) {
                    return found
                }
            }
        }

        if let view = self as? UIView {
            for subview in view.subviews {
                if let found = subview.findReceiveAccessibilityObject(
                    identifier: identifier,
                    visited: &visited
                ) {
                    return found
                }
            }
        }

        return nil
    }

    fileprivate var resolvedReceiveAccessibilityIdentifier: String? {
        if let identified = self as? UIAccessibilityIdentification,
           let identifier = identified.accessibilityIdentifier,
           !identifier.isEmpty {
            return identifier
        }
        let selector = NSSelectorFromString("accessibilityIdentifier")
        guard responds(to: selector) else { return nil }
        let identifier = value(forKey: "accessibilityIdentifier") as? String
        guard let identifier, !identifier.isEmpty else { return nil }
        return identifier
    }
}

extension UIView {
    func findReceiveSubview(accessibilityIdentifier: String) -> UIView? {
        guard let object = findReceiveAccessibilityObject(identifier: accessibilityIdentifier) else {
            return nil
        }
        if let view = object as? UIView {
            return view
        }
        if let container = (object as? UIAccessibilityElement)?.accessibilityContainer as? UIView {
            return container
        }
        return self
    }

    /// VoiceOver label of the identified control, including SwiftUI nodes that are not `UIView`s.
    func receiveAccessibilityLabel(identifier: String, timeout: TimeInterval = 2.0) -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        var found = findReceiveAccessibilityObject(identifier: identifier)
        while found == nil, Date() < deadline {
            setNeedsLayout()
            layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            found = findReceiveAccessibilityObject(identifier: identifier)
        }
        guard let object = found else {
            return nil
        }
        if let label = object.accessibilityLabel, !label.isEmpty {
            return label
        }
        if let uiLabel = object as? UILabel, let text = uiLabel.text, !text.isEmpty {
            return text
        }
        return object.accessibilityLabel
    }

    /// Frame of the identified control in this view's coordinate space.
    /// SwiftUI often publishes the match as a `UIAccessibilityElement`, not a `UIView`.
    func frameOfReceiveAccessibilityElement(identifier: String) -> CGRect? {
        guard let object = findReceiveAccessibilityObject(identifier: identifier) else {
            return nil
        }
        if let view = object as? UIView, view.window != nil || view.superview != nil {
            let converted = view.convert(view.bounds, to: self)
            if converted.width > 0, converted.height > 0 {
                return converted
            }
        }
        guard let window else {
            return convert(object.accessibilityFrame, from: nil)
        }
        let inWindow = window.convert(object.accessibilityFrame, from: nil)
        return convert(inWindow, from: window)
    }

    func tapReceiveSubview(
        accessibilityIdentifier: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        guard let object = findReceiveAccessibilityObject(identifier: accessibilityIdentifier) else {
            XCTFail(
                "No view with accessibility identifier \(accessibilityIdentifier)",
                file: file,
                line: line
            )
            return
        }

        if let view = object as? UIView {
            var target: UIView? = view
            while let current = target {
                if let control = current as? UIControl {
                    control.sendActions(for: .touchUpInside)
                    return
                }
                target = current.superview
            }
        }

        XCTAssertTrue(
            object.accessibilityActivate(),
            "Failed to activate view with accessibility identifier \(accessibilityIdentifier)",
            file: file,
            line: line
        )
    }
}

enum ReceiveViewTestHarness {
    @MainActor
    private static var retainedWindow: UIWindow?
    @MainActor
    private static var didEnableAutomation = false

    /// Host `view` in a scene-backed window, turn on the accessibility tree, and
    /// wait until SwiftUI has laid the hierarchy out.
    @MainActor
    static func host<Content: View>(
        _ view: Content,
        size: CGSize = CGSize(width: 393, height: 852)
    ) -> UIHostingController<Content> {
        enableAccessibilityAutomation()

        let hostingController = UIHostingController(rootView: view)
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
            if hasPublishedAccessibility(in: view) {
                window.layoutIfNeeded()
                view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                return
            }
        } while Date() < deadline
    }

    @MainActor
    private static func hasPublishedAccessibility(in root: UIView) -> Bool {
        var visited = Set<ObjectIdentifier>()
        return hasPublishedAccessibility(in: root, visited: &visited)
    }

    @MainActor
    private static func hasPublishedAccessibility(
        in object: NSObject,
        visited: inout Set<ObjectIdentifier>
    ) -> Bool {
        let identity = ObjectIdentifier(object)
        guard visited.insert(identity).inserted else { return false }

        if let identifier = object.resolvedReceiveAccessibilityIdentifier, !identifier.isEmpty {
            return true
        }
        if let label = object.accessibilityLabel, !label.isEmpty {
            return true
        }

        let childCount = object.accessibilityElementCount()
        if childCount != NSNotFound, childCount > 0 {
            for index in 0..<childCount {
                guard let child = object.accessibilityElement(at: index) as? NSObject else { continue }
                if hasPublishedAccessibility(in: child, visited: &visited) {
                    return true
                }
            }
        }

        if let elements = object.accessibilityElements {
            for element in elements {
                guard let child = element as? NSObject else { continue }
                if hasPublishedAccessibility(in: child, visited: &visited) {
                    return true
                }
            }
        }

        if let view = object as? UIView {
            for subview in view.subviews {
                if hasPublishedAccessibility(in: subview, visited: &visited) {
                    return true
                }
            }
        }

        return false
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
