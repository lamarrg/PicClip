import SwiftUI

struct ToolbarView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        // The toolbar wraps instead of clipping: when the window is too narrow to fit
        // every group on one row, ViewThatFits picks a stacked arrangement so all tools
        // stay visible (no horizontal scrolling, no controls falling off the edge).
        ViewThatFits(in: .horizontal) {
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

            // Narrow — each group on its own row.
            VStack(alignment: .leading, spacing: 8) {
                rotateControls
                flipControls
                aspectControls
                effectsControls
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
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
            .help("Rotate 90° left")

            Button { model.rotationAngle += 90 } label: {
                Image(systemName: "rotate.right")
            }
            .help("Rotate 90° right")

            Slider(value: $model.rotationAngle, in: -180...180)
                .frame(width: 120)
                .help("Free rotation (–180° to +180°)")

            HStack(spacing: 1) {
                TextField("", value: degreeBinding, format: .number.precision(.fractionLength(0...1)))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 52)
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
            .help("Flip horizontal")

            Toggle(isOn: $model.flipVertical) {
                Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down")
            }
            .toggleStyle(.button)
            .help("Flip vertical")
        }
    }

    // Effects — docked inline here, or popped out into a floating window.
    @ViewBuilder private var effectsControls: some View {
        HStack(spacing: 14) {
            if model.effectsDetached {
                Label("Effects floating", systemImage: "macwindow")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                Button {
                    model.effectsDetached = false
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                }
                .help("Dock the Effects controls back into the window")
            } else {
                EffectsPanelView(axis: .horizontal)
                Button {
                    model.effectsDetached = true
                } label: {
                    Image(systemName: "macwindow")
                }
                .help("Pop the Effects controls out into a floating window")
            }
        }
    }

    // Aspect — lock the crop selection to a width:height proportion; save/recall ratios.
    private var aspectControls: some View {
        HStack(spacing: 8) {
            Text("Aspect")
                .foregroundStyle(.secondary)
                .font(.caption)

            TextField("", value: aspectWBinding, format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 40)
                .help("Aspect ratio width")
            Text(":").foregroundStyle(.secondary)
            TextField("", value: aspectHBinding, format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 40)
                .help("Aspect ratio height")

            Toggle(isOn: $model.aspectLocked) {
                Image(systemName: model.aspectLocked ? "lock" : "lock.open")
            }
            .toggleStyle(.button)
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
            .help("Recall a saved ratio")

            Button {
                model.saveCurrentRatio()
            } label: {
                Image(systemName: "plus")
            }
            .disabled(!model.canSaveCurrentRatio)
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
