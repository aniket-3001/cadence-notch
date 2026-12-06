//
//  SquareArtwork.swift
//  Cover art that always fills a square without being stretched.
//
//  Album covers are square, but YouTube and other video sites send a wide 16:9 thumbnail. Forcing
//  that into a square squashes it. Wide or tall pictures are shown whole instead, centred over a
//  blurred copy of themselves, the way Apple's own players handle them.
//

import AppKit
import SwiftUI

struct SquareArtwork: View {
    let image: NSImage

    private var isSquareish: Bool {
        guard image.size.width > 0, image.size.height > 0 else { return true }
        return abs(image.size.width / image.size.height - 1) < 0.12
    }

    var body: some View {
        // Each layer is an overlay of the same square, so neither can change the other's size.
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if isSquareish {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    Image(nsImage: image)
                        .resizable().scaledToFill()
                        .blur(radius: 12)
                        .overlay(Color.black.opacity(0.28))
                }
            }
            .overlay {
                if !isSquareish {
                    Image(nsImage: image).resizable().scaledToFit()
                }
            }
            .clipped()
    }
}
