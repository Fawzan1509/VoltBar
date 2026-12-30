import Foundation
import Security

/// Safe optional iCloud Key-Value Store (`NSUbiquitousKeyValueStore`) settings sync.
/// Defensively detects whether the signed iCloud KVS entitlement exists so ad-hoc/unsigned builds
/// degrade gracefully without crashing or throwing exceptions.
final class CloudSettingsSync: ObservableObject {
    @Published private(set) var isEntitlementAvailable: Bool = false

    private let syncableKeys: [String] = [
        "vb.interfaceMode",
        "vb.liquidGlassEnabled",
        "vb.liquidGlassVariant",
        "vb.appearanceMode",
        "vb.menuBarMode",
        "vb.menuBarIconStyle",
        "vb.menuBarCustomFormat",
        "vb.menuBarStackedLayout",
        "vb.zenMenuBarEnabled",
        "vb.unplugReminderEnabled",
        "vb.unplugTargetPercent",
        "vb.lowBatteryAlertEnabled",
        "vb.lowBatteryThreshold",
        "vb.heatAlertEnabled",
        "vb.heatThresholdC",
        "vb.module.ssdSmart",
        "vb.module.pdoRails",
        "vb.module.sleepBlockers",
        "vb.module.usbPower",
        "vb.module.fansThermals",
        "vb.module.abBenchmark",
        "vb.module.rulesEngine",
        "vb.module.companionServer",
        "vb.module.cliAndShellCache"
    ]

    init() {
        self.isEntitlementAvailable = Self.hasICloudKVSEntitlement()
    }

    func pushIfEnabled(settings: AppSettings) {
        guard settings.iCloudSyncEnabled, isEntitlementAvailable else { return }
        let kvs = NSUbiquitousKeyValueStore.default
        let ud = UserDefaults.standard
        for key in syncableKeys {
            if let val = ud.object(forKey: key) {
                kvs.set(val, forKey: key)
            }
        }
        kvs.synchronize()
    }

    func pullIfEnabled(settings: AppSettings) {
        guard settings.iCloudSyncEnabled, isEntitlementAvailable else { return }
        let kvs = NSUbiquitousKeyValueStore.default
        let ud = UserDefaults.standard
        for key in syncableKeys {
            if let val = kvs.object(forKey: key) {
                ud.set(val, forKey: key)
            }
        }
        settings.reloadFromDefaults()
    }

    private static func hasICloudKVSEntitlement() -> Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let val = SecTaskCopyValueForEntitlement(task, "com.apple.developer.ubiquity-kvstore-identifier" as CFString, nil)
        if let str = val as? String, !str.isEmpty {
            return true
        }
        return false
    }
}
