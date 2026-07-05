import SwiftUI

/// The four image-effect controls — Sharpen, Grayscale, Sepia, RGB — each with its own
/// label, a slider, an editable percentage field, plus a Reset button for the whole panel.
/// Docked inline in `ToolbarView`; binds to `AppModel`, so edits drive the live preview
/// and every export path identically.
///
/// Layout: each effect is a compact, self-contained "chip" — a small caption label stacked
/// above a tight slider + percent field. Chips sit in a subtly bordered capsule so the four
/// groups read as distinct units. When the window is too narrow to fit the toolbar,
/// `ToolbarView` wraps the whole Effects group onto its own row, so nothing is ever clipped.
/// Labels are width-fixed and single-line, so text never wraps character-by-character.
struct EffectsPanelView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        // A plain row of chips. Overflow is handled by ToolbarView's wrapping layout (the
        // whole Effects group drops to its own row when the window is too narrow).
        HStack(alignment: .center, spacing: 10) {
            horizontalChip("Sharpen", systemImage: "sparkles") {
                compactSlider($model.sharpenAmount, range: 0...1, label: "Sharpen")
            }
            horizontalChip("Grayscale", systemImage: "circle.lefthalf.filled") {
                compactSlider($model.grayscaleAmount, range: 0...1, label: "Grayscale")
            }
            horizontalChip("Sepia", systemImage: "camera.filters") {
                compactSlider($model.sepiaAmount, range: 0...1, label: "Sepia")
            }
            rgbChip
            resetButton
        }
        .padding(.vertical, 2)
    }

    // MARK: - Chips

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
                channelRow("R", name: "Red channel",   color: .red,   value: $model.redMultiplier)
                channelRow("G", name: "Green channel", color: .green, value: $model.greenMultiplier)
                channelRow("B", name: "Blue channel",  color: .blue,  value: $model.blueMultiplier)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(chipBackground)
    }

    /// One RGB channel: a color-coded letter, a tight slider, and a percent field. `name` is the
    /// spoken accessibility name ("Red channel") — the visible letter alone is ambiguous.
    private func channelRow(_ label: String, name: String, color: Color,
                            value: Binding<Double>) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 11, alignment: .leading)
                .fixedSize()
            Slider(value: value, in: 0...2)
                .frame(width: 70)
                .controlSize(.mini)
                .accessibilityLabel(name)
                .help("\(label) channel (100% = unchanged)")
            percentField(value, range: 0...2, label: name)
        }
    }

    /// A compact slider + percent field for a 0...1 amount (horizontal chips). `label` names the
    /// controls for VoiceOver — the chip's visible caption is a separate, unassociated element.
    private func compactSlider(_ value: Binding<Double>, range: ClosedRange<Double>,
                               label: String) -> some View {
        HStack(spacing: 5) {
            Slider(value: value, in: range)
                .frame(width: 86)
                .controlSize(.mini)
                .accessibilityLabel(label)
            percentField(value, range: range, label: label)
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

    // MARK: - Reset

    private var resetButton: some View {
        Button {
            model.resetEffects()
        } label: {
            Image(systemName: "arrow.counterclockwise")
        }
        .controlSize(.small)
        .disabled(model.effectsAreDefault)
        .accessibilityLabel("Reset all effects")
        .help("Reset all effects to their default values")
    }

    // MARK: - Editable percentage field

    /// An editable percentage field that stays in lockstep with its slider. Shows the
    /// value as a whole-number percent; typing a number sets it, clamped to `range`.
    /// `label` names the field for VoiceOver (e.g. "Sharpen percentage").
    private func percentField(_ value: Binding<Double>, range: ClosedRange<Double>,
                              label: String) -> some View {
        HStack(spacing: 1) {
            TextField("", value: percentBinding(value, range: range), format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .font(.caption)
                .frame(width: 38)
                .accessibilityLabel("\(label) percentage")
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
