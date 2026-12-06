// swift-tools-version: 5.9
//
// Package.swift
// Builds the app's pure logic (timer cycle, sound synthesis, song models) on its own, so it can be
// tested quickly with `swift test`, with no app window, helper or permissions involved. The app
// itself is still built from boringNotch.xcodeproj; these are the same source files.
//

import PackageDescription

let package = Package(
    name: "Cadence",
    platforms: [.macOS(.v14)],
    targets: [
        // The files in Sources/CadenceLogic are links to the app's own source files.
        .target(
            name: "CadenceLogic",
            path: "Sources/CadenceLogic"
        ),
        .testTarget(
            name: "CadenceLogicTests",
            dependencies: ["CadenceLogic"],
            path: "Tests/CadenceLogicTests"
        ),
    ],
    swiftLanguageVersions: [.v5]
)
