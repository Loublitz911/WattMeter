import Foundation
import IOKit
import IOKit.ps
import ServiceManagement

// Alle Werte kommen direkt aus dem Mac: schnelle Messwerte vom SMC (System Management Controller),
// Akkudaten vom Akku-Controller („AppleSmartBattery“). Es gibt keinerlei Netzwerkzugriff.

struct PowerState: Equatable {
    var plugged = false
    var charging = false
    var fullyCharged = false
    var percent = 0

    var adapterW: Int?            // Nennleistung des Netzteils
    var adapterName: String?
    var adapterMaxV: Double?      // ausgehandelte USB‑C‑Spannung
    var adapterMaxA: Double?      // ausgehandelter maximaler Strom
    var inputV: Double?           // live gemessene Eingangsspannung
    var inputA: Double?           // live gemessener Eingangsstrom

    var inputW = 0.0              // Leistung, die gerade vom Netzteil kommt
    var systemW = 0.0             // Verbrauch des gesamten MacBooks
    var batteryW = 0.0            // + fließt in den Akku, − kommt aus dem Akku
    var batteryV = 0.0
    var batteryA = 0.0
    var batteryTempC: Double?

    var chargeMah: Int?
    var fullMah: Int?
    var designMah: Int?
    var cycleCount: Int?
    var minutesRemaining: Int?
}

/// Langsame, aber vollständige Daten vom Akku-Controller (aktualisiert sich nur alle paar Sekunden).
func readPowerState() -> PowerState? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }

    var props: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
          let d = props?.takeRetainedValue() as? [String: Any] else { return nil }

    let battery = d["BatteryData"] as? [String: Any] ?? [:]
    let telemetry = d["PowerTelemetryData"] as? [String: Any] ?? [:]
    let adapter = d["AdapterDetails"] as? [String: Any] ?? [:]

    func num(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue }
    func positive(_ v: Any?) -> Int? { num(v).flatMap { $0 > 0 ? $0 : nil } }

    var s = PowerState()
    s.plugged = d["ExternalConnected"] as? Bool ?? false
    s.charging = d["IsCharging"] as? Bool ?? false
    s.fullyCharged = d["FullyCharged"] as? Bool ?? false
    s.percent = num(d["CurrentCapacity"]) ?? 0
    s.cycleCount = num(d["CycleCount"])

    let mV = Double(num(d["Voltage"]) ?? 0)
    var mA = Double(num(d["InstantAmperage"]) ?? num(d["Amperage"]) ?? 0)
    if mA > 32_767 && mA < 65_536 { mA -= 65_536 }   // manche Macs liefern den Strom als 16‑Bit ohne Vorzeichen
    s.batteryV = mV / 1000
    s.batteryA = mA / 1000
    s.batteryW = mV * mA / 1_000_000

    if let load = num(telemetry["SystemLoad"]) {
        // Telemetrie ist in sich stimmig: Verbrauch = Eingang − Akkuleistung (+ = Akku lädt)
        s.systemW = Double(load) / 1000
        s.inputW = Double(num(telemetry["SystemPowerIn"]) ?? 0) / 1000
        if let bp = num(telemetry["BatteryPower"]) { s.batteryW = Double(bp) / 1000 }
    } else {
        s.systemW = max(0, -s.batteryW)
    }
    if let v = positive(telemetry["SystemVoltageIn"]) { s.inputV = Double(v) / 1000 }
    if let a = positive(telemetry["SystemCurrentIn"]) { s.inputA = Double(a) / 1000 }

    // Netzteil: zuerst die sofort aktualisierten Angaben von macOS, dann die des Akku-Controllers
    let external = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any] ?? [:]
    s.adapterW = positive(external[kIOPSPowerAdapterWattsKey]) ?? positive(adapter["Watts"])
    let kinds = ["usb brick": "USB power adapter (5 V)", "pd charger": "USB‑C power adapter (PD)"]   // keys for L()
    let description = (adapter["Description"] as? String).map { kinds[$0.lowercased()] ?? $0 }
    let name = (adapter["Name"] as? String) ?? (adapter["Manufacturer"] as? String) ?? description
    s.adapterName = name?.trimmingCharacters(in: .whitespaces).isEmpty == false ? name : nil
    if let v = positive(adapter["AdapterVoltage"]) { s.adapterMaxV = Double(v) / 1000 }
    if let a = positive(adapter["Current"]) { s.adapterMaxA = Double(a) / 1000 }

    s.chargeMah = positive(battery["AppleRawCurrentCapacity"]) ?? positive(d["AppleRawCurrentCapacity"])
    s.fullMah = positive(battery["AppleRawMaxCapacity"]) ?? positive(d["AppleRawMaxCapacity"])
    s.designMah = positive(battery["DesignCapacity"]) ?? positive(d["DesignCapacity"])
    if let t = num(d["Temperature"]), t > 0 { s.batteryTempC = Double(t) / 100 }

    let minutes = s.plugged ? num(d["AvgTimeToFull"]) : (num(d["AvgTimeToEmpty"]) ?? num(d["TimeRemaining"]))
    if let m = minutes, m > 0, m < 65_535, !s.plugged || s.charging { s.minutesRemaining = m }

    return s
}

/// Schnelle Messwerte vom SMC (etwa jede Sekunde neu) überschreiben die langsamen Werte.
func applyFastReadings(from smc: SMC, to s: inout PowerState) {
    let vin = smc.value("VD0R") ?? 0
    let ain = smc.value("ID0R") ?? 0
    s.inputV = vin > 0.5 ? vin : nil
    s.inputA = ain > 0.01 && vin > 0.5 ? ain : nil
    if let pin = smc.value("PDTR") { s.inputW = max(0, pin) }

    if let mV = smc.integerLE("B0AV", signed: false), mV > 1000,
       let mA = smc.integerLE("B0AC", signed: true) {
        s.batteryV = Double(mV) / 1000
        s.batteryA = Double(mA) / 1000
        s.batteryW = Double(mV) * Double(mA) / 1_000_000
        s.systemW = max(0, s.inputW - s.batteryW)      // wie Apples Telemetrie: Eingang − Akkuleistung
    } else if let total = smc.value("PSTR") {
        s.systemW = total
    }

    let temps = ["TB0T", "TB1T", "TB2T"].compactMap { smc.value($0) }.filter { $0 > -20 && $0 < 100 }
    if !temps.isEmpty { s.batteryTempC = temps.reduce(0, +) / Double(temps.count) }
}

/// Meldet macOS gerade Netzstrom? (wird bei jedem Ein-/Ausstecken sofort aktualisiert)
func macOSReportsACPower() -> Bool {
    (IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String?) == kIOPMACPowerKey
}

// MARK: - Verlauf

struct PowerSample: Identifiable {
    var id: Date { time }
    let time: Date
    let inputW: Double
    let systemW: Double
    let batteryW: Double
}

enum ChartRange: String, CaseIterable, Identifiable {
    case twoMin = "2 Min", tenMin = "10 Min", oneHour = "1 Std"
    var id: String { rawValue }
    var title: String {
        switch self { case .twoMin: L("2 min"); case .tenMin: L("10 min"); case .oneHour: L("1 h") }
    }
    var seconds: TimeInterval {
        switch self { case .twoMin: 120; case .tenMin: 600; case .oneHour: 3600 }
    }
    /// Wie viele Sekunden zu einem Punkt gemittelt werden (hält das Diagramm leicht).
    var bucket: Int {
        switch self { case .twoMin: 1; case .tenMin: 5; case .oneHour: 30 }
    }
}

struct ChargeSession {
    var since: Date?
    var peakW = 0.0
    var chargedWh = 0.0
}

/// Eigene Restzeit-Schätzung: Restladung ÷ durchschnittliche Entladeleistung der letzten 10 Minuten.
struct RuntimeEstimate: Equatable {
    let minutes: Int
    let averageDrainW: Double   // so viel gibt der Akku im Schnitt ab
    let basisMinutes: Int       // über wie viele Minuten gemittelt wurde (bis 10)
}

// MARK: - Modell

@MainActor
final class PowerModel: ObservableObject {
    static let shared = PowerModel(live: true)

    @Published var state = PowerState()
    @Published var history: [PowerSample] = []
    @Published var session = ChargeSession()
    @Published var runtime: RuntimeEstimate?
    @Published var hasBattery = true
    @Published var launchAtLogin: Bool
    @Published var showInMenuBar: Bool {
        didSet { UserDefaults.standard.set(showInMenuBar, forKey: "showInMenuBar") }
    }

    private let smc: SMC?
    private var slow: PowerState?
    private var lastSlowRead = Date.distantPast
    private var lastSample: Date?
    private var acPower = false
    private var timer: Timer?
    private var powerSourceSource: CFRunLoopSource?

    init(live: Bool) {
        showInMenuBar = UserDefaults.standard.object(forKey: "showInMenuBar") as? Bool ?? true
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
        smc = live ? SMC() : nil
        guard live else { return }

        acPower = macOSReportsACPower()
        refresh()

        // Sofort reagieren, wenn ein Netzteil ein- oder ausgesteckt wird
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let model = Unmanaged<PowerModel>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { model.powerSourceChanged() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSourceSource = source
        }

        // Messwerte zweimal pro Sekunde abfragen (der SMC liefert etwa jede Sekunde neue Werte)
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func powerSourceChanged() {
        acPower = macOSReportsACPower()
        refresh(forceSlow: true)
    }

    func refresh(forceSlow: Bool = false) {
        let now = Date()
        if forceSlow || slow == nil || now.timeIntervalSince(lastSlowRead) >= 2 {
            if let s = readPowerState() { slow = s }
            lastSlowRead = now
        }
        guard var s = slow else {
            if hasBattery && readPowerState() == nil { hasBattery = false }   // z. B. iMac / Mac mini
            return
        }

        if let smc {
            applyFastReadings(from: smc, to: &s)
            s.plugged = acPower || (s.inputV ?? 0) > 4      // Spannung am USB‑C-Eingang = Netzteil steckt
        }
        if s.plugged != slow?.plugged { s.minutesRemaining = nil }   // Restzeit des Akku-Controllers ist noch veraltet
        if s.plugged {
            if s.batteryW > 0.3 { s.charging = true }
        } else {
            s.charging = false
            s.inputW = 0
            s.inputV = nil
            s.inputA = nil
        }

        if s.plugged {
            if session.since == nil { session = ChargeSession(since: now) }
            if s.inputW > session.peakW { session.peakW = s.inputW }
        } else if session.since != nil {
            session = ChargeSession()
        }

        // Verlauf: ein Punkt pro Sekunde
        let dueSample = lastSample.map { now.timeIntervalSince($0) >= 0.95 } ?? true
        if dueSample {
            if let last = lastSample, s.plugged, s.batteryW > 0 {
                session.chargedWh += s.batteryW * min(now.timeIntervalSince(last), 5) / 3600
            }
            lastSample = now
            history.append(PowerSample(time: now, inputW: s.inputW, systemW: s.systemW, batteryW: s.batteryW))
            if history.count > 3700 { history.removeFirst(history.count - 3600) }   // 1 Stunde
        }

        // Anzeige einmal pro Sekunde erneuern – Ein-/Ausstecken aber sofort zeigen
        if dueSample || forceSlow || s.plugged != state.plugged {
            let estimate = estimateRuntime(for: s, now: now)
            if estimate != runtime { runtime = estimate }
            if s != state { state = s }
            LiveShare.shared.publish(self, now: now)
        }
    }

    /// Restzeit aus der Restladung und dem durchschnittlichen Verbrauch der letzten 10 Minuten.
    /// Nur wenn der Akku gerade leerer wird: im Akkubetrieb oder an einem zu schwachen Netzteil.
    func estimateRuntime(for s: PowerState, now: Date) -> RuntimeEstimate? {
        guard !s.plugged || s.batteryW < -0.5 else { return nil }
        let window = history.suffix(600).filter { now.timeIntervalSince($0.time) <= 600 }
        guard let first = window.first, window.count >= 60 else { return nil }   // mindestens 1 Minute Messwerte

        let averageSystemW = window.reduce(0) { $0 + $1.systemW } / Double(window.count)
        var averageInputW = 0.0
        if s.plugged, let since = session.since {
            // Ein (schwaches) Netzteil deckt einen Teil – zählt nur, seit es steckt
            let plugged = window.filter { $0.time >= since }
            if !plugged.isEmpty { averageInputW = plugged.reduce(0) { $0 + $1.inputW } / Double(plugged.count) }
        }
        let drainW = averageSystemW - averageInputW
        guard drainW > 0.5 else { return nil }

        let mAh = s.chargeMah.map { Double($0) } ?? s.fullMah.map { Double($0) * Double(s.percent) / 100 }
        guard let mAh, s.batteryV > 5 else { return nil }
        let minutes = Int((mAh * s.batteryV / 1000 / drainW * 60).rounded())
        guard minutes > 0, minutes < 100 * 60 else { return nil }
        let basis = max(1, Int((now.timeIntervalSince(first.time) / 60).rounded()))
        return RuntimeEstimate(minutes: minutes, averageDrainW: drainW, basisMinutes: min(basis, 10))
    }

    func samples(for range: ChartRange, now: Date) -> [PowerSample] {
        let cutoff = now.addingTimeInterval(-range.seconds)
        let start = history.firstIndex { $0.time >= cutoff } ?? history.endIndex
        let recent = history[start...]
        guard range.bucket > 1 else { return Array(recent) }

        // Mittelwerte über feste Zeitabschnitte (z. B. volle Minuten), damit die Linie nicht
        // bei jeder Sekunde neu „verrutscht“ – nur der jüngste Abschnitt ändert sich noch.
        let size = Double(range.bucket)
        var out: [PowerSample] = []
        out.reserveCapacity(Int(range.seconds / size) + 2)
        var key = Int.min, n = 0.0, sumIn = 0.0, sumSys = 0.0, sumBat = 0.0, lastTime = now
        func flush() {
            guard n > 0 else { return }
            out.append(PowerSample(time: lastTime, inputW: sumIn / n, systemW: sumSys / n, batteryW: sumBat / n))
        }
        for p in recent {
            let k = Int((p.time.timeIntervalSinceReferenceDate / size).rounded(.down))
            if k != key { flush(); key = k; n = 0; sumIn = 0; sumSys = 0; sumBat = 0 }
            n += 1; sumIn += p.inputW; sumSys += p.systemW; sumBat += p.batteryW; lastTime = p.time
        }
        flush()
        return out
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("WattMeter Anmeldeobjekt: \(error.localizedDescription)")
        }
        let status = SMAppService.mainApp.status
        if on && status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        launchAtLogin = status == .enabled || status == .requiresApproval
    }
}
