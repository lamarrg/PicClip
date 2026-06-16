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

            Divider().frame(height: 24)

            Text("Grayscale")
                .foregroundStyle(.secondary)
                .font(.caption)

            Slider(value: $model.grayscaleAmount, in: 0...1)
                .frame(width: 80)
                .help("Grayscale (0 = color, 1 = full gray)")

            Divider().frame(height: 24)

            Text("Sepia")
                .foregroundStyle(.secondary)
                .font(.caption)

            Slider(value: $model.sepiaAmount, in: 0...1)
                .frame(width: 80)
                .help("Sepia intensity")

            Divider().frame(height: 24)

            Text("RGB")
                .foregroundStyle(.secondary)
                .font(.caption)

            HStack(spacing: 4) {
                Text("R").font(.caption2).foregroundStyle(.red)
                Slider(value: $model.redMultiplier, in: 0...2)
                    .frame(width: 60)
                    .help("Red channel (1 = unchanged)")
                Text("G").font(.caption2).foregroundStyle(.green)
                Slider(value: $model.greenMultiplier, in: 0...2)
                    .frame(width: 60)
                    .help("Green channel (1 = unchanged)")
                Text("B").font(.caption2).foregroundStyle(.blue)
                Slider(value: $model.blueMultiplier, in: 0...2)
                    .frame(width: 60)
                    .help("Blue channel (1 = unchanged)")
            }

            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
