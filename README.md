# PicClip

A native macOS image cropping app for Apple Silicon: drag in an image, crop /
rotate / resize / apply quick effects, and export with control over format,
quality, and target file size. Fast launch, minimal UI, drag the result
straight out to Finder or Mail.

Originally built as a modern reimplementation of EasyCrop's (Yellow Mug
Software, 2014) core workflow — not a pixel-faithful clone, a functional one.

## Download

Grab the latest signed & notarized build from the
[Releases page](../../releases): open `PicClip.dmg`, drag PicClip into
Applications. On first launch macOS shows the normal "downloaded from the
internet, are you sure you want to open it?" prompt — that's expected for any
downloaded app, not a Gatekeeper block; click Open. No `xattr` workaround
needed — the app is Developer ID signed and notarized by Apple.

## Features

- **Image input** — drag-and-drop (JPEG, PNG, TIFF, GIF, HEIC), **File ▸
  Open…** (⌘O), drag-to-replace onto an open image, or **Edit ▸ Paste Image**
  from the clipboard
- **Crop** — draggable rectangle with 8 handles; optional aspect-ratio lock
  (free-form or a custom W:H you can save and recall); keyboard-operable
  (arrows move, ⇧-arrows resize, ⌥ for 10× steps) and VoiceOver accessible
- **Rotate** — arbitrary angle (slider or editable field) plus 90° snap
  buttons
- **Flip** — horizontal and vertical
- **Scale** — 10%–400%, with an editable exact-pixel output size
- **Zoom & pan** the working canvas (view-only, independent of output scale)
  — pinch or ⌘-scroll to zoom, two-finger scroll or ⌥-drag to pan
- **Effects** — sharpen, grayscale, sepia, per-channel RGB multipliers
- **Export** — JPEG, PNG, TIFF, GIF, WebP, and AVIF (macOS 14+ only), with a
  quality slider, a target-file-size field (JPEG), and a metadata
  (EXIF/GPS/camera) include/strip toggle
- **True fidelity preview** — the in-canvas preview toggle shows the actual
  encoded result (real compression artifacts and file size), not just a
  geometry preview
- **Drag to export** — drag the result straight to Finder or Mail via a
  native file promise, or save with ⌘S
- **Undo** for image replacement (⌘Z)

## Not included

- A Preferences pane (cursor style, action sound, timestamp overlay)
- A border/frame on exported images, and setting a Finder thumbnail icon on
  the output file — both considered and declined (the latter is redundant
  with Finder/QuickLook's own live thumbnails)
- WebP ICC/XMP metadata — EXIF carries through on export, ICC/XMP don't

## Build from source

### Prerequisites

- macOS 13 (Ventura) or later, Apple Silicon
- Xcode 15 or later
- [xcodegen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`
- [create-dmg](https://github.com/create-dmg/create-dmg) — `brew install create-dmg`
  (only needed to package a release via `notarize.sh`, not for building/running)

### Build & run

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

### Run tests

```bash
xcodebuild -project PicClip.xcodeproj -scheme PicClip test \
  -destination 'platform=macOS,arch=arm64'
```

## Signing & distribution

**Local use (default).** Ad-hoc / "Sign to Run Locally" — Xcode signs the build
automatically for the build machine. First launch on the *same* machine runs
without Gatekeeper workarounds. No paid Developer ID required. An ad-hoc build
copied to *another* Mac will be blocked by Gatekeeper (it must be notarized —
see below).

**Notarized build (for sharing your own fork).** To produce a build that opens
with a plain double-click on any Mac — no right-click→Open, no "Open Anyway",
no `xattr` — run:

```bash
./notarize.sh            # clean Release build → sign → notarize → staple → package
./notarize.sh --no-build # reuse the last Release build (skip rebuild)
```

This builds Release, signs with **Developer ID Application** + hardened
runtime + a secure timestamp, submits to Apple's notary service (waits for
the verdict), staples the ticket (so it validates offline), verifies with
`spctl`, and packages a sendable, styled **`PicClip.dmg`** (universal
x86_64 + arm64) — app icon + an Applications-folder alias, drag to install.
Notarization is **per-build** — re-run the script after any code change you
want to redistribute (~2–5 min, mostly Apple's queue).

One-time prerequisites (interactive, tied to an Apple ID — not done by the
script):

1. A **Developer ID Application** certificate in the keychain (Xcode ▸
   Settings ▸ Accounts ▸ Manage Certificates ▸ ＋ ▸ Developer ID Application).
   An "Apple Development" cert *cannot* notarize.
2. A stored `notarytool` credential:

   ```bash
   xcrun notarytool store-credentials "PicClip-notary" \
     --apple-id "<apple-id>" --team-id <TEAM_ID> --password "<app-specific-password>"
   ```

   Use the **Developer ID** team ID (find it with
   `security find-identity -v -p codesigning` — it's in parentheses after the
   cert name), and an app-specific password from appleid.apple.com.
3. `cp notarize.local.sh.example notarize.local.sh`, then fill in `IDENTITY`
   (the full cert string from `security find-identity`) and `PROFILE` (the
   profile name from step 2). `notarize.local.sh` is gitignored — your name
   and Team ID never get committed or pushed.

The bundle is a single statically-linked executable (libwebp compiles in; no
nested frameworks/dylibs). `notarize.sh` signs it with the App Sandbox
entitlements (`PicClip/PicClip.entitlements`) — a bare re-sign would silently
strip them, so verify after building: `codesign -d --entitlements :- PicClip.app`.

## Deployment target

macOS 13.0 (Ventura) — chosen as the lowest target supporting the SwiftUI
APIs in use.

## Dependencies

One Swift Package: [libwebp](https://github.com/SDWebImage/libwebp-Xcode)
(Google's reference WebP codec). macOS's ImageIO can *read* WebP but has no
WebP *encoder*, so WebP export is the only format that cannot use Apple's
stack — libwebp supplies it. Xcode resolves and builds it automatically on
first build (needs network once). Every other format (JPEG / PNG / TIFF /
GIF / AVIF) still goes through Apple's ImageIO; no other third-party code is
used. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for libwebp's
license text.

## Architecture

All pixel operations run on the original-resolution `CGImage`, never on the
display-scaled copy. `ImagingCore/` (`ImageProcessor`, `Exporter`,
`MetadataCarrier`, `ViewGeometry`) has no AppKit/SwiftUI imports and is fully
unit-tested. The crop overlay is an AppKit `NSView` (with `isFlipped = true`)
wrapped in `NSViewRepresentable` for precise mouse-event handling and
coordinate mapping. `Exporter` encodes via `CGImageDestination` for all
formats except WebP, which is encoded with libwebp (`WebPEncodeRGBA`).

## License

MIT — see [LICENSE](LICENSE). Third-party license notices (libwebp) are in
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
