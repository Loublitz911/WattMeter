import Foundation

/// Stellt die Messwerte anderen Apps auf diesem Mac zur Verfügung (z. B. Dynamic Notch).
/// Alles bleibt lokal: jede Sekunde eine System-Nachricht mit den aktuellen Werten,
/// alle 30 Sekunden eine kleine Datei mit dem Verlauf der letzten Stunde.
///
/// Nachricht:  io.github.loublitz911.wattmeter.live  (DistributedNotificationCenter, userInfo = Werte)
/// Datei:      ~/Library/Application Support/WattMeter/live.json  (gleiche Werte + "history")
@MainActor
final class LiveShare {
    static let shared = LiveShare()
    static let notification = Notification.Name("io.github.loublitz911.wattmeter.live")
    static let formatVersion = 1

    private var lastFileWrite = Date.distantPast

    let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WattMeter", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("live.json")
    }()

    func publish(_ model: PowerModel, now: Date) {
        let s = model.state
        var info: [String: Any] = [
            "version": Self.formatVersion,
            "updated": now.timeIntervalSince1970,
            "plugged": s.plugged,
            "charging": s.charging,
            "percent": s.percent,
            "inputW": s.inputW,
            "systemW": s.systemW,
            "batteryW": s.batteryW,
            "batteryV": s.batteryV,
        ]
        if let w = s.adapterW { info["adapterW"] = w }
        if let t = s.batteryTempC { info["batteryTempC"] = t }
        if let mAh = s.chargeMah { info["remainingWh"] = Double(mAh) * s.batteryV / 1000 }
        if let r = model.runtime {
            info["runtimeMinutes"] = r.minutes
            info["runtimeAverageW"] = r.averageDrainW
            info["runtimeBasisMinutes"] = r.basisMinutes
        }

        DistributedNotificationCenter.default().postNotificationName(
            Self.notification, object: nil, userInfo: info, deliverImmediately: true)

        guard now.timeIntervalSince(lastFileWrite) >= 30 else { return }
        lastFileWrite = now
        // Verlauf der letzten Stunde als 30‑Sekunden-Mittelwerte: [Zeit, Verbrauch, Netzteil, Akku]
        info["history"] = model.samples(for: .oneHour, now: now).map {
            [$0.time.timeIntervalSince1970, $0.systemW, $0.inputW, $0.batteryW]
        }
        if let data = try? JSONSerialization.data(withJSONObject: info) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
