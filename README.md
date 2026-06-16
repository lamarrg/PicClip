# QuickCrop

Native macOS image cropping app for Apple Silicon. Reimplements the core loop of
EasyCrop (Yellow Mug Software, 2014): drop an image → crop / rotate / resize → export.
Not a pixel-faithful clone — a functional reimplementation of the essential workflow.

## Prerequisites

- macOS 13 (Ventura) or later, Apple Silicon
- Xcode 15 or later
- [xcodegen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`

## Build & run

```bash
xcodegen generate
open QuickCrop.xcodeproj
```

Or headless:

```bash
xcodebuild -project QuickCrop.xcodeproj -scheme QuickCrop -configuration Release build
# .app lands in build/Release/QuickCrop.app
open build/Release/QuickCrop.app
```

## Run tests

```bash
xcodebuild -project QuickCrop.xcodeproj -scheme QuickCrop test \
  -destination 'platform=macOS,arch=arm64'
```

## Signing

Ad-hoc / "Sign to Run Locally". Built and signed automatically by Xcode for the
build machine. First launch on the same machine runs without Gatekeeper workarounds.
No paid Developer ID required.

## Deployment target

macOS 13.0 (Ventura) — chosen as the lowest target supporting the SwiftUI APIs in use.

## Shipped features (v1)

- **Drag-and-drop** image input (JPEG, PNG, TIFF, GIF, HEIC) or **File → Open**
- **Crop** — adjustable rectangle with 8 draggable handles; move by dragging inside
- **Rotate** — arbitrary angle (slider, −180° to +180°) + 90° left/right buttons
- **Flip** — horizontal and vertical
- **Scale** — 10%–400% slider with live pixel-dimension readout
- **Sharpen** — `CISharpenLuminance` amount slider
- **Desaturate** — `CIColorControls` greyscale toggle
- **Export** — JPEG / PNG / TIFF / GIF / WebP via Save panel (Cmd-S)
  - JPEG / WebP quality slider
  - Target file-size field (KB) — binary search converges quality to fit (JPEG only)
  - EXIF / GPS / TIFF metadata preserved from source (JPEG / PNG / TIFF / GIF;
    WebP encodes pixels only — libwebp's simple encoder writes no metadata chunk)
- **Drag to export** — "⠿ Drag" handle in export bar delivers a file promise to
  Finder or Mail via `NSFilePromiseProvider`

## Deferred (not in v1)

- **Clipboard paste** — `NSPasteboard.general.readObjects(forClasses: [NSImage.self])` hook; not built
- **Border / frame on export** — Core Graphics rect before export; not built
- **Zoom in/out** — scroll gesture or ±buttons on the image view; not built
- **Preferences** — cursor style, action sound, timestamp overlay; not built
- **Finder thumbnail icon** — `NSWorkspace.setIcon(_:forFile:options:)`; not built

## Dependencies

One Swift Package: [libwebp](https://github.com/SDWebImage/libwebp-Xcode) (Google's
reference WebP codec). macOS's ImageIO can *read* WebP but has no WebP *encoder*, so
WebP export is the only format that cannot use Apple's stack — libwebp supplies it.
Xcode resolves and builds it automatically on first build (needs network once). Every
other format (JPEG / PNG / TIFF / GIF) still goes through Apple's ImageIO; no other
third-party code is used.

## Architecture

All pixel operations run on the original-resolution `CGImage`, never on the
display-scaled copy. `ImagingCore/` (`ImageProcessor`, `Exporter`, `MetadataCarrier`,
`ViewGeometry`) has no AppKit/SwiftUI imports and is fully unit-tested. The crop
overlay is an AppKit `NSView` (with `isFlipped = true`) wrapped in
`NSViewRepresentable` for precise mouse-event handling and coordinate mapping.
`Exporter` encodes via `CGImageDestination` for all formats except WebP, which is
encoded with libwebp (`WebPEncodeRGBA`).
