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

            // Effects
            Text("Sharpen")
                .foregroundStyle(.secondary)
                .font(.caption)

            HStack(spacing: 4) {
                Slider(value: $model.sharpenAmount, in: 0...1)
                    .frame(width: 80)
                    .help("Sharpen amount")
                Image(systemName: "sparkles")
                    .foregroundStyle(model.sharpenAmount > 0 ? Color.primary : Color.secondary)
                    .font(.caption)
            }

            Toggle(isOn: $model.desaturate) {
                Image(systemName: "circle.lefthalf.filled")
            }
            .toggleStyle(.button)
            .help("Desaturate (greyscale)")

            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
