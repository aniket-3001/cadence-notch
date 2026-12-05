//
//  NotchSearchField.swift
//  A text field that works inside the notch, whose window normally refuses the keyboard.
//
//  While the field is being edited it lets the notch window become the key window and
//  keeps the notch from closing; both are undone when editing ends.
//

import AppKit
import SwiftUI

struct NotchSearchField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var onSubmit: () -> Void
    /// Bump this number to put the cursor in the field, such as when its surrounding box is clicked.
    var focusTrigger: Int = 0

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> KeyableTextField {
        let field = KeyableTextField()
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12)
        field.textColor = .white
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        return field
    }

    func updateNSView(_ field: KeyableTextField, context: Context) {
        context.coordinator.parent = self
        if field.placeholderString != placeholder { field.placeholderString = placeholder }
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            DispatchQueue.main.async {
                field.mouseDownFocus()
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NotchSearchField
        var lastFocusTrigger = 0
        init(_ parent: NotchSearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if selector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                // Esc clears what was typed first; a second Esc leaves the field.
                if !textView.string.isEmpty {
                    textView.string = ""
                    parent.text = ""
                } else {
                    control.window?.makeFirstResponder(nil)
                }
                return true
            }
            return false
        }
    }
}

final class KeyableTextField: NSTextField {
    private var holdingInteraction = false
    /// The app that had the keyboard before we took it, so typing can be handed back to it.
    private var previousApp: NSRunningApplication?
    private var resignObserver: NSObjectProtocol?

    override func becomeFirstResponder() -> Bool {
        if let panel = window as? BoringNotchSkyLightWindow {
            let front = NSWorkspace.shared.frontmostApplication
            if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
            panel.allowsKeyboardInput = true
            panel.makeKey()
        }
        let accepted = super.becomeFirstResponder()
        if accepted, !holdingInteraction {
            holdingInteraction = true
            Task { @MainActor in SharingStateManager.shared.beginInteraction() }
            // If the notch loses the keyboard (you clicked into another app), editing is over:
            // let go of the hold, or the notch would stay open forever.
            if let panel = window {
                resignObserver = NotificationCenter.default.addObserver(
                    forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
                ) { [weak self] _ in
                    self?.window?.makeFirstResponder(nil)
                    self?.release(restoreFocus: false)
                }
            }
        }
        return accepted
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        release()
    }

    override func removeFromSuperview() {
        release()
        super.removeFromSuperview()
    }

    private func release(restoreFocus: Bool = true) {
        if let observer = resignObserver {
            NotificationCenter.default.removeObserver(observer)
            resignObserver = nil
        }
        if let panel = window as? BoringNotchSkyLightWindow {
            panel.allowsKeyboardInput = false
        }
        if holdingInteraction {
            // Give the keyboard back to what the user was using, but never pull focus away from
            // an app they have just moved to themselves.
            if restoreFocus, NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                previousApp?.activate()
            }
            previousApp = nil
            holdingInteraction = false
            Task { @MainActor in SharingStateManager.shared.endInteraction() }
        }
    }

    /// Focuses the field from code, doing what a click on it would do.
    func mouseDownFocus() {
        if let panel = window as? BoringNotchSkyLightWindow { panel.allowsKeyboardInput = true }
        window?.makeFirstResponder(self)
    }

    // The notch is not the active app, so the click that focuses the field must also be delivered to it.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        // Clicking the field must be able to make the (normally key-refusing) window key first.
        if let panel = window as? BoringNotchSkyLightWindow {
            panel.allowsKeyboardInput = true
        }
        super.mouseDown(with: event)
    }
}
