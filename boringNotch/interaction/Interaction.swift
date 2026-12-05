//
//  Interaction.swift
//  Shared pointer behaviour for the notch: cursor shapes, hover highlights and press feedback.
//
//  Mac apps tell people something is clickable by changing the cursor and lighting the control up
//  under it. These helpers keep that consistent across every tab.
//

import AppKit
import SwiftUI

// MARK: - Cursor

private struct PointerCursor: ViewModifier {
    enum Kind { case link, text, grab }
    let kind: Kind
    @State private var inside = false

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            switch kind {
            case .link: content.pointerStyle(.link)
            case .text: content.pointerStyle(.horizontalText)
            case .grab: content.pointerStyle(.grabIdle)
            }
        } else {
            // Older systems: push the hand while the pointer is over the view.
            content.onHover { hovering in
                guard hovering != inside else { return }
                inside = hovering
                let cursor: NSCursor = kind == .text ? .iBeam : (kind == .grab ? .openHand : .pointingHand)
                if hovering { cursor.push() } else { NSCursor.pop() }
            }
        }
    }
}

// MARK: - Hover highlight

private struct HoverHighlight: ViewModifier {
    var cornerRadius: CGFloat
    var opacity: Double
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(hovering ? opacity : 0))
            )
            .onHover { inside in
                withAnimation(.easeOut(duration: 0.12)) { hovering = inside }
            }
    }
}

extension View {
    /// The pointing-hand cursor, for anything that can be clicked.
    func pointerCursor() -> some View { modifier(PointerCursor(kind: .link)) }

    /// The text (I-beam) cursor, for anywhere you can type.
    func textCursor() -> some View { modifier(PointerCursor(kind: .text)) }

    /// An open-hand cursor, for things you drag such as sliders.
    func grabCursor() -> some View { modifier(PointerCursor(kind: .grab)) }

    /// A soft highlight that fades in under the pointer.
    func hoverHighlight(cornerRadius: CGFloat = 8, opacity: Double = 0.10) -> some View {
        modifier(HoverHighlight(cornerRadius: cornerRadius, opacity: opacity))
    }

    /// Hover highlight and hand cursor together: the standard look of a clickable row or chip.
    func clickableRow(cornerRadius: CGFloat = 8, opacity: Double = 0.10) -> some View {
        hoverHighlight(cornerRadius: cornerRadius, opacity: opacity).pointerCursor()
    }
}

// MARK: - Press feedback

/// Shrinks slightly while pressed, so a click is felt even when the action is slow to show.
struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}
