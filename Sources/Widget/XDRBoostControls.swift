import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Control Center Toggle (Configurable per Brightness Preset)

struct XDRToggleControlValue: Sendable {
    let isOn: Bool
    let activeLevelLabel: String
    let preset: BoostPreset
}

struct XDRToggleValueProvider: AppIntentControlValueProvider {
    func previewValue(configuration: XDRToggleConfiguration) -> XDRToggleControlValue {
        XDRToggleControlValue(
            isOn: false,
            activeLevelLabel: configuration.preset.shortLabel,
            preset: configuration.preset
        )
    }

    func currentValue(configuration: XDRToggleConfiguration) async throws -> XDRToggleControlValue {
        let state = XDRIPC.readState()
        let isOn: Bool
        if let targetCode = configuration.preset.levelCode {
            isOn = state.isActive && state.levelCode == targetCode
        } else {
            isOn = state.isActive
        }
        return XDRToggleControlValue(
            isOn: isOn,
            activeLevelLabel: state.levelLabel,
            preset: configuration.preset
        )
    }
}

struct XDRBoostToggleControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: XDRIPC.toggleControlKind, provider: XDRToggleValueProvider()) { value in
            ControlWidgetToggle(
                value.preset.controlTitle,
                isOn: value.isOn,
                action: ToggleXDRIntent(preset: value.preset)
            ) { isOn in
                Label(
                    isOn ? value.activeLevelLabel : "Off",
                    systemImage: isOn ? "sun.max.fill" : "sun.max"
                )
            }
            .tint(.yellow)
        }
        .displayName("XDR Boost Toggle")
        .description("Toggle XDR brightness boost on or off for a chosen brightness level.")
    }
}

// MARK: - Control Center Stepper / Cycle Button

struct XDRCycleValueProvider: ControlValueProvider {
    var previewValue: XDRIPC.State {
        XDRIPC.State(isActive: false, levelCode: 200)
    }

    func currentValue() async throws -> XDRIPC.State {
        XDRIPC.readState()
    }
}

struct XDRBoostCycleControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: XDRIPC.cycleControlKind, provider: XDRCycleValueProvider()) { state in
            ControlWidgetButton(action: CycleXDRIntent()) {
                Label(
                    state.isActive ? "XDR \(state.levelLabel)" : "XDR Off",
                    systemImage: symbolName(for: state)
                )
            }
            .tint(state.isActive ? .yellow : .secondary)
        }
        .displayName("XDR Boost Stepper")
        .description("Cycle XDR brightness through Off, 1.5x, 2.0x, 3.0x, and 4.0x.")
    }

    private func symbolName(for state: XDRIPC.State) -> String {
        guard state.isActive else { return "sun.min" }
        switch state.levelCode {
        case ..<250: return "sun.max"
        default: return "sun.max.fill"
        }
    }
}
