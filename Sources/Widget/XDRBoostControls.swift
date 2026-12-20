import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Control Center Control (Configurable Brightness Toggle)

struct XDRToggleControlValue: Sendable {
    let isOn: Bool
    let activeLevelLabel: String
    let preset: BoostPreset
}

struct XDRToggleValueProvider: AppIntentControlValueProvider {
    func previewValue(configuration: XDRToggleConfiguration) -> XDRToggleControlValue {
        XDRToggleControlValue(
            isOn: false,
            activeLevelLabel: configuration.preset == .lastUsed ? "2.0x" : configuration.preset.shortLabel,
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
        .displayName("Boost Brightness")
        .description("Toggle MacBook XDR brightness boost on or off.")
    }
}
