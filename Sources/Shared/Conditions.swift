import Foundation
import IOKit.ps

extension Conditions {
    static func read() -> Conditions {
        let heat: Heat
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: heat = .normal
        case .fair: heat = .warm
        case .serious: heat = .serious
        case .critical: heat = .critical
        @unknown default: heat = .critical
        }
        var sample = Conditions(pluggedIn: nil, percent: nil, heat: heat)
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return sample }
        if let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() {
            sample.pluggedIn = (source as String) == kIOPSACPowerValue
        }
        guard let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return sample }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue()
                    as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = details[kIOPSMaxCapacityKey] as? Int,
                  maximum > 0, (0...maximum).contains(current) else { continue }
            sample.percent = Int(Double(current) * 100 / Double(maximum))
            break
        }
        return sample
    }
}
