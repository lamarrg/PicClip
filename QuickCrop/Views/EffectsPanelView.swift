import SwiftUI

/// The four image-effect controls — Sharpen, Grayscale, Sepia, RGB — each with its own
/// label, a slider, an editable percentage field, plus a Reset button for the whole panel.
///
/// Shared between the docked toolbar (`axis: .horizontal`) and the floating Effects
/// window (`axis: .vertical`). Both bind to the same `AppModel`, so edits in either
/// place drive the live preview and every export path identically.
///
/// Layout strategy:
/// - **Horizontal (docked):** each effect is a compact, self-contained "chip" — a small
///   caption label stacked above a tight slider + percent field. Chips sit in a subtly
///   bordered capsule so the four groups read as distinct units. When the window is too
///   narrow to fit the toolbar, `ToolbarView` wraps the whole Effects group onto its own
///   row, so nothing is ever clipped. Labels are width-fixed and single-line, so text
///   never wraps character-by-character.
/// - **Vertical (floating):** a roomy stacked layout with leading labels and wide sliders.
struct EffectsPanelView: View {
    @EnvironmentObject var model: AppModel
    var axis: Axis = .horizontal

    var body: some View {
        if axis == .horizontal {
            // Docked: a plain row of chips. Overflow is handled by ToolbarView's wrapping
            // layout (the whole Effects group drops to its own row when the window is too
            // narrow), so no inner horizontal scroll is needed here.
            HStack(alignment: .center, spacing: 10) {
                horizontalChip("Sharpen", systemImage: "sparkles") {
                    compactSlider($model.sharpenAmount, range: 0...1)
                }
                horizontalChip("Grayscale", systemImage: "circle.lefthalf.filled") {
                    compactSlider($model.grayscaleAmount, range: 0...1)
                }
                horizontalChip("Sepia", systemImage: "camera.filters") {
                    compactSlider($model.sepiaAmount, range: 0...1)
                }
                rgbChip
                resetButton
            }
            .padding(.vertical, 2)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                verticalRow("Sharpen", systemImage: "sparkles", value: $model.sharpenAmount, range: 0...1)
                Divider()
                verticalRow("Grayscale", systemImage: "circle.lefthalf.filled", value: $model.grayscaleAmount, range: 0...1)
                Divider()
                verticalRow("Sepia", systemImage: "camera.filters", value: $model.sepiaAmount, range: 0...1)
                Divider()
                verticalRGBGroup
                Divider()
                HStack {
                    Spacer()
                    resetButton
                }
            }
        }
    }

    // MARK: - Horizontal (docked) chips

    /// A single bordered chip: a caption header (icon + title) above a compact control.
    private func horizontalChip<Content: View>(_ title: String,
                                               systemImage: String,
                                               @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .fixedSize()
            content()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(chipBackground)
    }

    /// The RGB chip — a caption header above three color-coded channel rows.
    private var rgbChip: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("RGB", systemImage: "slider.horizontal.3")
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                channelRow("R", color: .red,   value: $model.redMultiplier)
                channelRow("G", color: .green, value: $model.greenMultiplier)
                channelRow("B", color: .blue,  value: $model.blueMultiplier)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(chipBackground)
    }

    /// One RGB channel: a color-coded letter, a tight slider, and a percent field.
    private func channelRow(_ label: String, color: Color, value: Binding<Double>) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 11, alignment: .leading)
                .fixedSize()
            Slider(value: value, in: 0...2)
                .frame(width: 70)
                .controlSize(.mini)
                .help("\(label) channel (100% = unchanged)")
            percentField(value, range: 0...2)
        }
    }

    /// A compact slider + percent field for a 0...1 amount (horizontal chips).
    private func compactSlider(_ value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 5) {
            Slider(value: value, in: range)
                .frame(width: 86)
                .controlSize(.mini)
            percentField(value, range: range)
        }
    }

    private var chipBackground: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
            )
    }

    // MARK: - Vertical (floating) rows

    /// A 0...1 effect amount as a labeled row: leading label, wide slider, percent field.
    private func verticalRow(_ title: String, systemImage: String,
                             value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.callout)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .frame(width: 96, alignment: .leading)
                .fixedSize()
            Slider(value: value, in: range)
                .frame(minWidth: 140)
                .help("\(title) amount")
            percentField(value, range: range)
        }
    }

    private var verticalRGBGroup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("RGB Channels", systemImage: "slider.horizontal.3")
                .font(.callout)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .fixedSize()
            verticalChannelRow("Red",   color: .red,   value: $model.redMultiplier)
            verticalChannelRow("Green", color: .green, value: $model.greenMultiplier)
            verticalChannelRow("Blue",  color: .blue,  value: $model.blueMultiplier)
        }
    }

    private func verticalChannelRow(_ label: String, color: Color, value: Binding<Double>) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.callout.weight(.medium))
                .foregroundStyle(color)
                .frame(width: 96, alignment: .leading)
                .fixedSize()
            Slider(value: value, in: 0...2)
                .frame(minWidth: 140)
                .help("\(label) channel (100% = unchanged)")
            percentField(value, range: 0...2)
        }
    }

    // MARK: - Reset

    @ViewBuilder private var resetButton: some View {
        Button {
            model.resetEffects()
        } label: {
            if axis == .horizontal {
                Image(systemName: "arrow.counterclockwise")
            } else {
                Label("Reset", systemImage: "arrow.counterclockwise")
            }
        }
        .controlSize(.small)
        .disabled(model.effectsAreDefault)
        .help("Reset all effects to their default values")
    }

    // MARK: - Editable percentage field

    /// An editable percentage field that stays in lockstep with its slider. Shows the
    /// value as a whole-number percent; typing a number sets it, clamped to `range`.
    private func percentField(_ value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 1) {
            TextField("", value: percentBinding(value, range: range), format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .font(.caption)
                .frame(width: 38)
                .help("Type a percentage")
            Text("%")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize()
        }
    }

    /// Bridges a 0-based `Double` to an integer percentage, clamping input to `range`.
    private func percentBinding(_ value: Binding<Double>, range: ClosedRange<Double>) -> Binding<Int> {
        Binding(
            get: { Int((value.wrappedValue * 100).rounded()) },
            set: {
                let v = Double($0) / 100.0
                value.wrappedValue = min(max(v, range.lowerBound), range.upperBound)
            }
        )
    }
}
