// swift-tools-version: 5.9
import PackageDescription

// Local package that vendors libimagequant + libspng (static xcframeworks) and a tiny C shim
// (CQuantPNG.c) exposing ONE function: quantize RGBA → indexed PNG bytes, with a real quality /
// color-count dial. Replaces the awxkee `pngquant` SwiftPM package, whose Swift API only exposed
// libimagequant "speed" (no quality control). See QuickCrop/Export/LossyPNGEncoder.swift.
let package = Package(
    name: "CQuantPNG",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "CQuantPNG", targets: ["CQuantPNG"]),
    ],
    targets: [
        .target(
            name: "CQuantPNG",
            dependencies: ["libimagequant", "libspng"],
            linkerSettings: [
                .linkedLibrary("z"),   // libspng uses system zlib
                .linkedLibrary("m"),   // libimagequant uses libm
            ]
        ),
        .binaryTarget(name: "libimagequant", path: "Frameworks/libimagequant.xcframework"),
        .binaryTarget(name: "libspng",       path: "Frameworks/libspng.xcframework"),
    ]
)
