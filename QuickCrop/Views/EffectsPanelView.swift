import SwiftUI

/// The four image-effect controls — Sharpen, Grayscale, Sepia, RGB — each with its
/// own label and a live value readout.
///
/// Shared between the docked toolbar (`axis: .horizontal`) and the floating Effects
/// window (`axis: .vertical`). Both bind to the same `AppModel`, so edits in either
/// place drive the live preview and every export path identically.
struct EffectsPanelView: View {
    @EnvironmentObject var model: AppModel
    var axis: Axis = .horizontal

    private var sliderWidth: CGFloat   { axis == .horizontal ? 90 : 150 }
    private var rgbSliderWidth: CGFloat { axis == .horizontal ? 64 : 130 }
    private var labelWidth: CGFloat?    { axis == .vertical ? 74 : nil }

    var body: some View {
        if axis == .horizontal {
            HStack(spacing: 12) { groups }
        } else {
            VStack(alignment: .leading, spacing: 12) { groups }
        }
    }

    @ViewBuilder private var groups: some View {
        amountRow("Sharpen", value: $model.sharpenAmount, icon: "sparkles")
        divider
        amountRow("Grayscale", value: $model.grayscaleAmount)
        divider
        amountRow("Sepia", value: $model.sepiaAmount)
        divider
        rgbGroup
    }

    @ViewBuilder private var divider: some View {
        if axis == .horizontal { Divider().frame(height: 28) }
        else { Divider() }
    }

    // MARK: - Rows

    /// A 0...1 effect amount, shown as a percentage.
    private func amountRow(_ title: String, value: Binding<Double>, icon: String? = nil) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: labelWidth, alignment: .leading)
            Slider(value: value, in: 0...1)
                .frame(width: sliderWidth)
                .help("\(title) amount")
            Text("\(Int(value.wrappedValue * 100))%")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
            if let icon {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(value.wrappedValue > 0 ? Color.primary : Color.secondary)
            }
        }
    }

    /// Per-channel RGB multipliers (0...2, 100% = unchanged).
    @ViewBuilder private var rgbGroup: some View {
        if axis == .horizontal {
            HStack(spacing: 8) {
                Text("RGB").font(.caption).foregroundStyle(.secondary)
                channel("R", color: .red,   value: $model.redMultiplier)
                channel("G", color: .green, value: $model.greenMultiplier)
                channel("B", color: .blue,  value: $model.blueMultiplier)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("RGB").font(.caption).foregroundStyle(.secondary)
                channel("R", color: .red,   value: $model.redMultiplier)
                channel("G", color: .green, value: $model.greenMultiplier)
                channel("B", color: .blue,  value: $model.blueMultiplier)
            }
        }
    }

    private func channel(_ label: String, color: Color, value: Binding<Double>) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(color)
                .frame(width: axis == .vertical ? 14 : nil, alignment: .leading)
            Slider(value: value, in: 0...2)
                .frame(width: rgbSliderWidth)
                .help("\(label) channel (100% = unchanged)")
            Text("\(Int(value.wrappedValue * 100))%")
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
        }
    }
}
