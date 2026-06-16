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

            Slider(value: $model.rotationAngle, in: -180...180, step: 1)
                .frame(width: 120)
                .help("Free rotation (–180° to +180°)")

            Text("\(Int(model.rotationAngle))°")
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)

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
}
