import Foundation
import notify

enum XDRIPC {
    static let bundleIdentifier = "me.sandydoo.xdr-boost"
    static let toggleControlKind = "me.sandydoo.xdr-boost.control.toggle"
    static let cycleControlKind = "me.sandydoo.xdr-boost.control.cycle"
    static let sliderWidgetKind = "me.sandydoo.xdr-boost.widget.slider"

    static let stateName = "me.sandydoo.xdr-boost.state"
    static let cmdOff = "me.sandydoo.xdr-boost.cmd.off"
    static let cmdToggle = "me.sandydoo.xdr-boost.cmd.toggle"
    static let cmdCycle = "me.sandydoo.xdr-boost.cmd.cycle"
    static let cmdOpenSettings = "me.sandydoo.xdr-boost.cmd.settings"

    static let presetCodes: [UInt64] = [150, 200, 300, 400]

    static func cmdOn(levelCode: UInt64) -> String {
        "me.sandydoo.xdr-boost.cmd.on.\(levelCode)"
    }

    struct State: Equatable, Sendable {
        let isActive: Bool
        let levelCode: UInt64
        let maxEDRCode: UInt64

        var multiplier: Double {
            let code = levelCode > 0 ? levelCode : 200
            return Double(code) / 100.0
        }

        var maxEDR: Double {
            let code = maxEDRCode > 0 ? maxEDRCode : 100
            return Double(code) / 100.0
        }

        var levelLabel: String {
            String(format: "%.1fx", multiplier)
        }

        var packed: UInt64 {
            let activeBit: UInt64 = isActive ? 1 : 0
            let levelBits = (levelCode & 0x7FFF) << 1
            let edrBits = (maxEDRCode & 0xFFFF) << 16
            return activeBit | levelBits | edrBits
        }

        init(isActive: Bool, levelCode: UInt64, maxEDRCode: UInt64 = 1600) {
            self.isActive = isActive
            self.levelCode = levelCode
            self.maxEDRCode = maxEDRCode
        }

        init(packed: UInt64) {
            self.isActive = (packed & 1) != 0
            let rawLevel = (packed >> 1) & 0x7FFF
            let rawEDR = (packed >> 16) & 0xFFFF
            self.levelCode = rawLevel > 0 ? rawLevel : 200
            self.maxEDRCode = rawEDR > 0 ? rawEDR : 100
        }
    }

    static func readState() -> State {
        var token: Int32 = 0
        var packed: UInt64 = 0
        if notify_register_check(stateName, &token) == NOTIFY_STATUS_OK {
            notify_get_state(token, &packed)
            notify_cancel(token)
        }
        return State(packed: packed)
    }

    static func post(_ name: String) {
        notify_post(name)
    }
}
