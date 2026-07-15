# PicClip

Native macOS image cropping app for Apple Silicon. Reimplements the core loop of
EasyCrop (Yellow Mug Software, 2014): drop an image → crop / rotate / resize → export.
Not a pixel-faithful clone — a functional reimplementation of the essential workflow.

## Prerequisites

- macOS 13 (Ventura) or later, Apple Silicon
- Xcode 15 or later
- [xcodegen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`
- [create-dmg](https://github.com/create-dmg/create-dmg) — `brew install create-dmg` (only needed to package a release via `notarize.sh`, not for building/running)

## Build & run

```bash
xcodegen generate
open PicClip.xcodeproj
```

Or headless:

```bash
xcodebuild -project PicClip.xcodeproj -scheme PicClip -configuration Release build
# .app lands in build/Release/PicClip.app
open build/Release/PicClip.app
```

## Run tests

```bash
xcodebuild -project PicClip.xcodeproj -scheme PicClip test \
  -destination 'platform=macOS,arch=arm64'
```

## Signing & distribution

**Local use (default).** Ad-hoc / "Sign to Run Locally" — Xcode signs the build
automatically for the build machine. First launch on the *same* machine runs without
Gatekeeper workarounds. No paid Developer ID required. An ad-hoc build copied to
*another* Mac will be blocked by Gatekeeper (it must be notarized — see below).

**Notarized build (for sharing).** To produce a build that opens with a plain
double-click on any Mac — no right-click→Open, no "Open Anyway", no `xattr` — run:

```bash
./notarize.sh            # clean Release build → sign → notarize → staple → package
./notarize.sh --no-build # reuse the last Release build (skip rebuild)
```

This builds Release, signs with **Developer ID Application** + hardened runtime + a
secure timestamp, submits to Apple's notary service (waits for the verdict), staples
the ticket (so it validates offline), verifies with `spctl`, and packages a sendable,
styled **`PicClip.dmg`** (universal x86_64 + arm64) — app icon + an Applications-folder
alias, drag to install. Notarization is **per-build** — re-run the script after any code
change you want to redistribute (~2–5 min, mostly Apple's queue).

One-time prerequisites (interactive, tied to an Apple ID — not done by the script):

1. A **Developer ID Application** certificate in the keychain (Xcode ▸ Settings ▸
   Accounts ▸ Manage Certificates ▸ ＋ ▸ Developer ID Application). An "Apple
   Development" cert *cannot* notarize.
2. A stored `notarytool` credential:

   ```bash
   xcrun notarytool store-credentials "PicClip-notary" \
     --apple-id "<apple-id>" --team-id <TEAM_ID> --password "<app-specific-password>"
   ```

   Use the **Developer ID** team ID (find it with
   `security find-identity -v -p codesigning` — it's in parentheses after the cert
   name), and an app-specific password from appleid.apple.com.
3. `cp notarize.local.sh.example notarize.local.sh`, then fill in `IDENTITY` (the
   full cert string from `security find-identity`) and `PROFILE` (the profile name
   from step 2). `notarize.local.sh` is gitignored — your name and Team ID never get
   committed or pushed.

The bundle is a single statically-linked executable (libwebp compiles in; no nested
frameworks/dylibs). `notarize.sh` signs it with the App Sandbox entitlements
(`PicClip/PicClip.entitlements`) — a bare re-sign would silently strip them, so
verify after building: `codesign -d --entitlements :- PicClip.app`.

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
