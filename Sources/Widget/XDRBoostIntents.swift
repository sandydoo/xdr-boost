import AppIntents
import Foundation

enum BoostPreset: String, AppEnum, Sendable {
    case lastUsed = "last"
    case subtle = "1.5"
    case normal = "2.0"
    case bright = "3.0"
    case max = "4.0"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Brightness"

    static let caseDisplayRepresentations: [BoostPreset: DisplayRepresentation] = [
        .lastUsed: "Last Used",
        .subtle: "1.5x — Subtle",
        .normal: "2.0x — Normal",
        .bright: "3.0x — Bright",
        .max: "4.0x — Max",
    ]

    var levelCode: UInt64? {
        switch self {
        case .lastUsed: return nil
        case .subtle: return 150
        case .normal: return 200
        case .bright: return 300
        case .max: return 400
        }
    }

    var shortLabel: String {
        switch self {
        case .lastUsed: return "XDR Boost"
        case .subtle: return "1.5x"
        case .normal: return "2.0x"
        case .bright: return "3.0x"
        case .max: return "4.0x"
        }
    }

    var controlTitle: String {
        switch self {
        case .lastUsed: return "XDR Boost"
        default: return "XDR \(shortLabel)"
        }
    }
}

enum SliderLevel: String, AppEnum, CaseIterable, Sendable {
    case off = "off"
    case subtle = "1.5"
    case normal = "2.0"
    case bright = "3.0"
    case max = "4.0"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Brightness Level"

    static let caseDisplayRepresentations: [SliderLevel: DisplayRepresentation] = [
        .off: "Off",
        .subtle: "1.5x",
        .normal: "2.0x",
        .bright: "3.0x",
        .max: "4.0x",
    ]

    var levelCode: UInt64? {
        switch self {
        case .off: return nil
        case .subtle: return 150
        case .normal: return 200
        case .bright: return 300
        case .max: return 400
        }
    }

    var shortLabel: String {
        switch self {
        case .off: return "Off"
        default: return "\(rawValue)x"
        }
    }

    var stepIndex: Int {
        switch self {
        case .off: return 0
        case .subtle: return 1
        case .normal: return 2
        case .bright: return 3
        case .max: return 4
        }
    }

    static func from(state: XDRIPC.State) -> SliderLevel {
        guard state.isActive else { return .off }
        switch state.levelCode {
        case ..<175: return .subtle
        case 175..<250: return .normal
        case 250..<350: return .bright
        default: return .max
        }
    }
}

// MARK: - Control Configuration

struct XDRToggleConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "XDR Boost Toggle"
    static let description = IntentDescription("Choose which brightness level this toggle controls.")

    @Parameter(title: "Brightness", default: .normal)
    var preset: BoostPreset
}

// MARK: - Intents

struct ToggleXDRIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Toggle XDR Boost"
    static let description = IntentDescription("Turn MacBook XDR brightness boost on or off.")

    @Parameter(title: "Enabled")
    var value: Bool

    @Parameter(title: "Brightness", default: .normal)
    var preset: BoostPreset

    init() {}

    init(preset: BoostPreset) {
        self.preset = preset
    }

    func perform() async throws -> some IntentResult {
        if value {
            if let code = preset.levelCode {
                XDRIPC.post(XDRIPC.cmdOn(levelCode: code))
                await waitForState { $0.isActive && $0.levelCode == code }
            } else {
                let current = XDRIPC.readState()
                let code = XDRIPC.presetCodes.min {
                    abs(Int64($0) - Int64(current.levelCode)) < abs(Int64($1) - Int64(current.levelCode))
                } ?? 200
                XDRIPC.post(XDRIPC.cmdOn(levelCode: code))
                await waitForState { $0.isActive }
            }
        } else {
            XDRIPC.post(XDRIPC.cmdOff)
            await waitForState { !$0.isActive }
        }
        return .result()
    }
}

struct CycleXDRIntent: AppIntent {
    static let title: LocalizedStringResource = "Cycle XDR Brightness"
    static let description = IntentDescription("Step through Off, 1.5x, 2.0x, 3.0x, and 4.0x XDR brightness boost.")

    func perform() async throws -> some IntentResult {
        let before = XDRIPC.readState()
        XDRIPC.post(XDRIPC.cmdCycle)
        await waitForState { $0 != before }
        return .result()
    }
}

struct SetXDRLevelIntent: AppIntent {
    static let title: LocalizedStringResource = "Set XDR Brightness"
    static let description = IntentDescription("Set XDR brightness boost to a specific level.")

    @Parameter(title: "Level")
    var level: SliderLevel

    init() {}

    init(level: SliderLevel) {
        self.level = level
    }

    func perform() async throws -> some IntentResult {
        if let code = level.levelCode {
            XDRIPC.post(XDRIPC.cmdOn(levelCode: code))
            await waitForState { $0.isActive && $0.levelCode == code }
        } else {
            XDRIPC.post(XDRIPC.cmdOff)
            await waitForState { !$0.isActive }
        }
        return .result()
    }
}

struct OpenXDRSettingsIntent: AppIntent {
    static let title: LocalizedStringResource = "Open XDR Boost Settings"
    static let description = IntentDescription("Open the XDR Boost settings window.")

    func perform() async throws -> some IntentResult {
        XDRIPC.post(XDRIPC.cmdOpenSettings)
        return .result()
    }
}

private func waitForState(_ predicate: (XDRIPC.State) -> Bool) async {
    for _ in 0..<20 {
        if predicate(XDRIPC.readState()) {
            return
        }
        try? await Task.sleep(nanoseconds: 15_000_000)
    }
}
