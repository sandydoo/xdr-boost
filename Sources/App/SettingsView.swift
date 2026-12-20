import SwiftUI

struct SettingsView: View {
    @Bindable var controller: XDRController

    private let presets: [(label: String, level: Double?)] = [
        ("Off", nil),
        ("1.5x", 1.5),
        ("2.0x", 2.0),
        ("3.0x", 3.0),
        ("4.0x", 4.0),
    ]

    private var selectedSegment: Double {
        guard controller.isActive else { return 0 }
        let rounded = (controller.boostLevel * 10).rounded() / 10
        if [1.5, 2.0, 3.0, 4.0].contains(rounded) {
            return rounded
        }
        return -1
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: controller.isActive ? "sun.max.fill" : "sun.max")
                        .font(.title2)
                        .foregroundStyle(controller.isActive ? .yellow : .secondary)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("XDR Brightness Boost")
                            .font(.headline)
                        Text(statusSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Toggle("", isOn: Binding(
                        get: { controller.isActive },
                        set: { controller.setActive($0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                .padding(.vertical, 2)
            }

            Section("Brightness") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        ForEach(presets, id: \.label) { preset in
                            let isSelected = preset.level == nil
                                ? !controller.isActive
                                : (controller.isActive && abs(controller.boostLevel - (preset.level ?? 0)) < 0.05)

                            Button {
                                if let level = preset.level {
                                    controller.activate(at: level)
                                } else {
                                    controller.setActive(false)
                                }
                            } label: {
                                Text(preset.label)
                                    .font(.callout.weight(.medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.07))
                                    )
                                    .foregroundStyle(isSelected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "sun.min")
                            .foregroundStyle(.secondary)
                        Slider(
                            value: $controller.boostLevel,
                            in: 1.0...4.0,
                            step: 0.1
                        )
                        Image(systemName: "sun.max.fill")
                            .foregroundStyle(.yellow)
                        Text(String(format: "%.1fx", controller.boostLevel))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Options") {
                Toggle("Launch at login", isOn: $controller.launchAtLogin)
                Toggle("Global shortcut (⌃⌥⌘V)", isOn: $controller.hotkeyEnabled)
                Toggle("Hide overlay during screenshots", isOn: $controller.screenshotSuppressionEnabled)
                Toggle("Show menu bar icon", isOn: $controller.showMenuBarIcon)
            }

            Section("Widgets") {
                Text("Add XDR Boost Toggle or Cycle controls in Control Center → Edit Controls, or add the Segmented Brightness widget from Edit Widgets.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: true, vertical: true)
    }

    private var statusSubtitle: String {
        if controller.maxEDR <= 1.0 {
            return "No XDR-capable display detected"
        }
        if controller.isActive {
            return "\(String(format: "%.1fx", controller.boostLevel)) active · \(controller.activeDisplayName) (\(String(format: "%.0fx", controller.maxEDR)) max EDR)"
        }
        return "Off · \(controller.activeDisplayName) (\(String(format: "%.0fx", controller.maxEDR)) max EDR)"
    }
}
