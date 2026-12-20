import AppIntents
import SwiftUI
import WidgetKit

struct XDRSliderEntry: TimelineEntry {
    let date: Date
    let state: XDRIPC.State
}

struct XDRSliderProvider: TimelineProvider {
    func placeholder(in context: Context) -> XDRSliderEntry {
        XDRSliderEntry(date: .now, state: XDRIPC.State(isActive: true, levelCode: 200))
    }

    func getSnapshot(in context: Context, completion: @escaping (XDRSliderEntry) -> Void) {
        completion(XDRSliderEntry(date: .now, state: XDRIPC.readState()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<XDRSliderEntry>) -> Void) {
        let entry = XDRSliderEntry(date: .now, state: XDRIPC.readState())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct XDRSliderWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: XDRSliderEntry

    private var activeLevel: SliderLevel {
        SliderLevel.from(state: entry.state)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: entry.state.isActive ? "sun.max.fill" : "sun.max")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(entry.state.isActive ? .yellow : .secondary)

                Text("XDR Boost")
                    .font(.headline)

                Spacer()

                Text(entry.state.isActive ? entry.state.levelLabel : "Off")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(entry.state.isActive ? .yellow : .secondary)

                Button(intent: OpenXDRSettingsIntent()) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if family == .systemSmall {
                smallLayout
            } else {
                mediumSegmentedSlider
            }
        }
        .padding(4)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var mediumSegmentedSlider: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(SliderLevel.allCases, id: \.self) { level in
                    let isFilled = entry.state.isActive && level != .off && level.stepIndex <= activeLevel.stepIndex
                    let isCurrent = level == activeLevel

                    Button(intent: SetXDRLevelIntent(level: level)) {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(segmentColor(level: level, isFilled: isFilled, isCurrent: isCurrent))
                                .frame(height: 30)
                                .overlay {
                                    if isCurrent {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
                                    }
                                }

                            Text(level.shortLabel)
                                .font(.caption2.weight(isCurrent ? .bold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(isCurrent ? .primary : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var smallLayout: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach([SliderLevel.subtle, .normal, .bright, .max], id: \.self) { level in
                    let isFilled = entry.state.isActive && level.stepIndex <= activeLevel.stepIndex
                    let isCurrent = level == activeLevel

                    Button(intent: SetXDRLevelIntent(level: level)) {
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(segmentColor(level: level, isFilled: isFilled, isCurrent: isCurrent))
                                .frame(height: 28)

                            Text(level.rawValue)
                                .font(.system(size: 10, weight: isCurrent ? .bold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(isCurrent ? .primary : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }

            Button(intent: SetXDRLevelIntent(level: entry.state.isActive ? .off : .normal)) {
                Text(entry.state.isActive ? "Turn Off" : "Boost 2.0x")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(entry.state.isActive ? Color.primary.opacity(0.1) : Color.yellow.opacity(0.25))
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private func segmentColor(level: SliderLevel, isFilled: Bool, isCurrent: Bool) -> Color {
        if level == .off {
            return isCurrent ? Color.primary.opacity(0.28) : Color.primary.opacity(0.08)
        }
        if isFilled {
            return Color.yellow.opacity(isCurrent ? 0.95 : 0.65)
        }
        return Color.primary.opacity(0.08)
    }
}

struct XDRBoostSliderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: XDRIPC.sliderWidgetKind, provider: XDRSliderProvider()) { entry in
            XDRSliderWidgetView(entry: entry)
        }
        .configurationDisplayName("XDR Brightness Slider")
        .description("Segmented brightness slider for MacBook XDR displays.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
