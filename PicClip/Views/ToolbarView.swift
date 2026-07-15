import SwiftUI

struct ToolbarView: View {
    @EnvironmentObject var model: AppModel

    // The available toolbar width, read via a background GeometryReader. The arrangement is chosen
    // from this @State rather than ViewThatFits: ViewThatFits speculatively re-measures ALL of its
    // candidate layouts (each containing the heavy effects bar) on every layout pass, and a
    // crop-resize drag triggers a layout pass per tick — that re-measurement was the stutter.
    // Choosing by width means the effects bar renders once and isn't re-measured during a drag
    // (the toolbar's width doesn't change while you resize the crop).
    @State private var availableWidth: CGFloat = 1000

    var body: some View {
        arrangement
            .padding(.horizontal)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(widthReader)
            .background(Color(nsColor: .windowBackgroundColor))
    }

    /// Reads the toolbar's width without affecting layout, updating `availableWidth` only when it
    /// actually changes (a window resize) — never during a crop drag.
    private var widthReader: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { availableWidth = geo.size.width }
                .onChange(of: geo.size.width) { newWidth in availableWidth = newWidth }
        }
    }

    /// The toolbar groups laid out for the current width — wraps to more rows as it narrows, so
    /// every control stays visible (no clipping, no horizontal scrolling). Thresholds are biased
    /// high so a row only stays unwrapped when it comfortably fits.
    @ViewBuilder private var arrangement: some View {
        if availableWidth >= 1520 {
            // Wide — everything on one row.
            HStack(spacing: 14) {
                rotateControls
                groupDivider
                flipControls
                groupDivider
                aspectControls
                groupDivider
                effectsControls
            }
        } else if availableWidth >= 880 {
            // Rotate + Flip + Aspect on one row, Effects drops below.
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    rotateControls
                    groupDivider
                    flipControls
                    groupDivider
                    aspectControls
                }
                effectsControls
            }
        } else if availableWidth >= 600 {
            // Two rows of pairs.
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    rotateControls
                    groupDivider
                    flipControls
                }
                HStack(spacing: 14) {
                    aspectControls
                    groupDivider
                    effectsControls
                }
            }
        } else {
            // Narrow — each group on its own row.
            VStack(alignment: .leading, spacing: 8) {
                rotateControls
                flipControls
                aspectControls
                effectsControls
            }
        }
    }

    // MARK: - Tool groups
    //
    // Each group is a self-contained HStack so it never wraps internally — only whole
    // groups move between rows. Dividers are added between groups per arrangement above,
    // so a wrapped row never starts with a stray separator.

    private var rotateControls: some View {
        HStack(spacing: 14) {
            Text("Rotate")
                .foregroundStyle(.secondary)
                .font(.caption)

            Button { model.rotationAngle -= 90 } label: {
                Image(systemName: "rotate.left")
            }
            .accessibilityLabel("Rotate 90 degrees left")
            .help("Rotate 90° left")

            Button { model.rotationAngle += 90 } label: {
                Image(systemName: "rotate.right")
            }
            .accessibilityLabel("Rotate 90 degrees right")
            .help("Rotate 90° right")

            Slider(value: $model.rotationAngle, in: -180...180)
                .frame(width: 120)
                .accessibilityLabel("Rotation angle")
                .help("Free rotation (–180° to +180°)")

            HStack(spacing: 1) {
                TextField("", value: degreeBinding, format: .number.precision(.fractionLength(0...1)))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 52)
                    .accessibilityLabel("Rotation angle in degrees")
                    .help("Type a rotation angle in degrees (–180 to 180); decimals allowed")
                Text("°")
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }

            Button {
                model.rotationAngle = 0
            } label: {
                Image(systemName: "arrow.counterclockwise")
            }
            .disabled(model.rotationAngle == 0)
            .accessibilityLabel("Reset rotation")
            .help("Reset rotation to 0°")
        }
    }

    private var flipControls: some View {
        HStack(spacing: 14) {
            Text("Flip")
                .foregroundStyle(.secondary)
                .font(.caption)

            Toggle(isOn: $model.flipHorizontal) {
                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
            }
            .toggleStyle(.button)
            .accessibilityLabel("Flip horizontal")
            .help("Flip horizontal")

            Toggle(isOn: $model.flipVertical) {
                Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down")
            }
            .toggleStyle(.button)
            .accessibilityLabel("Flip vertical")
            .help("Flip vertical")
        }
    }

    // Effects — Sharpen / Grayscale / Sepia / RGB, docked inline in the toolbar.
    private var effectsControls: some View {
        EffectsPanelView()
    }

    // Aspect — lock the crop selection to a width:height proportion; save/recall ratios.
    private var aspectControls: some View {
        HStack(spacing: 8) {
            Text("Aspect")
                .foregroundStyle(.secondary)
                .font(.caption)

            TextField("", value: aspectWBinding, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 40)
                .accessibilityLabel("Aspect ratio width")
                .help("Aspect ratio width")
            Text(":").foregroundStyle(.secondary)
            TextField("", value: aspectHBinding, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 40)
                .accessibilityLabel("Aspect ratio height")
                .help("Aspect ratio height")

            Toggle(isOn: $model.aspectLocked) {
                Image(systemName: model.aspectLocked ? "lock" : "lock.open")
            }
            .toggleStyle(.button)
            .accessibilityLabel("Lock aspect ratio")
            .help(model.aspectLocked
                  ? "Aspect ratio locked — click to unlock (Free)"
                  : "Lock the crop to this width : height")

            Menu {
                if model.savedRatios.isEmpty {
                    Text("No saved ratios")
                } else {
                    ForEach(model.savedRatios) { r in
                        Button(r.label) { model.applyRatio(r) }
                    }
                    Divider()
                    Menu("Remove") {
                        ForEach(model.savedRatios) { r in
                            Button(role: .destructive) {
                                model.removeRatio(r)
                            } label: {
                                Text(r.label)
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "bookmark")
            }
            .accessibilityLabel("Saved ratios")
            .help("Recall a saved ratio")

            Button {
                model.saveCurrentRatio()
            } label: {
                Image(systemName: "plus")
            }
            .disabled(!model.canSaveCurrentRatio)
            .accessibilityLabel("Save current ratio")
            .help("Save this width : height for later")
        }
    }

    private var groupDivider: some View {
        Divider().frame(height: 24)
    }

    /// Clamps the typed aspect-ratio width/height to non-negative; the lock only applies
    /// once both are > 0 (see AppModel.aspectRatioValue).
    private var aspectWBinding: Binding<Double> {
        Binding(get: { model.aspectW }, set: { model.aspectW = max(0, $0) })
    }
    private var aspectHBinding: Binding<Double> {
        Binding(get: { model.aspectH }, set: { model.aspectH = max(0, $0) })
    }

    /// Backs the rotation text field. Reads the angle rounded to one decimal place (so the
    /// continuous slider doesn't show a long fractional tail) and clamps typed input —
    /// including decimals — to the slider's –180…180 range.
    private var degreeBinding: Binding<Double> {
        Binding(
            get: { (model.rotationAngle * 10).rounded() / 10 },
            set: { model.rotationAngle = min(max($0, -180), 180) }
        )
    }
}
