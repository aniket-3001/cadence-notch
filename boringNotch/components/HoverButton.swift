//
//  HoverButton.swift
//  boringNotch
//
//  Created by Kraigo on 04.09.2024.
//

import SwiftUI

struct HoverButton: View {
    var icon: String
    var iconColor: Color = .primary
    var scale: Image.Scale = .medium
    /// What the button does; shown as a tooltip and read out by VoiceOver.
    var label: String = ""
    /// A short mark (such as "1") drawn as a small filled badge on the icon's corner.
    var badge: String? = nil
    var action: () -> Void
    var contentTransition: ContentTransition = .symbolEffect;
    
    @State private var isHovering = false

    var body: some View {
        let size = CGFloat(scale == .large ? 40 : 30)
        
        Button(action: action) {
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .frame(width: size, height: size)
                .overlay {
                    Capsule()
                        .fill(isHovering ? Color.gray.opacity(0.2) : .clear)
                        .frame(width: size, height: size)
                        .overlay {
                            Image(systemName: icon)
                                .foregroundColor(iconColor)
                                .contentTransition(contentTransition)
                                .font(scale == .large ? .largeTitle : .body)
                                .overlay(alignment: .topTrailing) {
                                    if let badge {
                                        Text(badge)
                                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                                            .foregroundStyle(.black)
                                            .frame(width: 12, height: 12)
                                            .background(Circle().fill(iconColor))
                                            .offset(x: 6, y: -5)
                                            .transition(.scale.combined(with: .opacity))
                                    }
                                }
                        }
                }
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
        .pointerCursor()
        .help(label)
        .accessibilityLabel(label)
        // Reach a little past the visible circle so a near miss still counts as a click.
        .contentShape(Rectangle().inset(by: -4))
        .onHover { hovering in
            withAnimation(.smooth(duration: 0.3)) {
                isHovering = hovering
            }
        }
    }
}
