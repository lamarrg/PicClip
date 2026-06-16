import SwiftUI

struct ToolbarView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 14) {
            // Rotate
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

            Divider().frame(height: 24)

            // Flip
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

            Divider().frame(height: 24)

            // Effects — docked inline here, or popped out into a floating window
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

            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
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
