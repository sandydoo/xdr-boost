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
        Group {
            if family == .systemSmall {
                smallToggleView
            } else {
                wideSegmentedSliderView
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    // MARK: - Small: Simple On/Off Toggle

    private var smallToggleView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Button(intent: ToggleXDRIntent(value: !entry.state.isActive, preset: .lastUsed)) {
                    ZStack {
                        Circle()
                            .fill(entry.state.isActive ? Color.yellow : Color.primary.opacity(0.12))
                            .frame(width: 48, height: 48)

                        Image(systemName: entry.state.isActive ? "sun.max.fill" : "sun.max")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(entry.state.isActive ? Color.black : Color.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button(intent: OpenXDRSettingsIntent()) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(6)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Button(intent: ToggleXDRIntent(value: !entry.state.isActive, preset: .lastUsed)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Boost Brightness")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(entry.state.isActive ? entry.state.levelLabel : "Off")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(entry.state.isActive ? .yellow : .secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
        .padding(4)
    }

    // MARK: - Medium (Wide): Segmented Brightness Slider

    private var wideSegmentedSliderView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: entry.state.isActive ? "sun.max.fill" : "sun.max")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(entry.state.isActive ? .yellow : .secondary)

                Text("Boost Brightness")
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
                        .padding(5)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }

            // Segmented brightness track styled after macOS slider controls
            HStack(spacing: 3) {
                ForEach(SliderLevel.allCases, id: \.self) { level in
                    let isFilled = entry.state.isActive && level != .off && level.stepIndex <= activeLevel.stepIndex
                    let isCurrent = level == activeLevel

                    Button(intent: SetXDRLevelIntent(level: level)) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(segmentFill(level: level, isFilled: isFilled, isCurrent: isCurrent))

                            Text(level.shortLabel)
                                .font(.caption.weight(isCurrent ? .bold : .semibold))
                                .monospacedDigit()
                                .foregroundStyle(segmentTextColor(level: level, isFilled: isFilled, isCurrent: isCurrent))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 44)
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            )
        }
        .padding(4)
    }

    private func segmentFill(level: SliderLevel, isFilled: Bool, isCurrent: Bool) -> AnyShapeStyle {
        if level == .off {
            return AnyShapeStyle(isCurrent ? Color.primary.opacity(0.22) : Color.clear)
        }
        if isFilled {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [
                        Color.yellow.opacity(isCurrent ? 0.98 : 0.80),
                        Color.orange.opacity(isCurrent ? 0.88 : 0.65),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        return AnyShapeStyle(Color.primary.opacity(0.05))
    }

    private func segmentTextColor(level: SliderLevel, isFilled: Bool, isCurrent: Bool) -> Color {
        if isFilled {
            return Color.black.opacity(isCurrent ? 0.92 : 0.72)
        }
        return isCurrent ? .primary : .secondary
    }
}

struct XDRBoostSliderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: XDRIPC.sliderWidgetKind, provider: XDRSliderProvider()) { entry in
            XDRSliderWidgetView(entry: entry)
        }
        .configurationDisplayName("Boost Brightness")
        .description("Toggle XDR brightness boost or step through brightness levels.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
