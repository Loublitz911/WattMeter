// Entwickler-Werkzeug: rendert die Oberfläche als PNG (echter Zustand + simuliertes Laden),
// damit sich das Layout ohne angeschlossenes Netzteil prüfen lässt. Nicht Teil der App.
// Bauen: swiftc -parse-as-library Sources/SMC.swift Sources/PowerData.swift Sources/Views.swift Sources/Localization.swift Tools/Snapshot.swift -o snapshot
import SwiftUI
import AppKit

@main
struct Snapshot {
    @MainActor static func main() {
        _ = NSApplication.shared
        let dir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

        let live = PowerModel(live: false)
        live.refresh()
        if let smc = SMC() { var s = live.state; applyFastReadings(from: smc, to: &s); live.state = s }
        fill(live, input: live.state.inputW, load: live.state.systemW)
        live.runtime = live.estimateRuntime(for: live.state, now: Date())

        let demo = PowerModel(live: false)
        var c = PowerState()
        c.plugged = true; c.charging = true; c.percent = 72
        c.adapterW = 96; c.adapterName = "96W USB-C Power Adapter"; c.adapterMaxV = 20; c.adapterMaxA = 4.7
        c.inputV = 20.1; c.inputA = 2.28; c.inputW = 45.8; c.systemW = 12.3; c.batteryW = 31.9
        c.batteryV = 12.42; c.batteryA = 2.57; c.minutesRemaining = 65; c.cycleCount = 209
        c.chargeMah = 3741; c.fullMah = 5474; c.designMah = 6249; c.batteryTempC = 41.3
        demo.state = c
        demo.session = ChargeSession(since: Date().addingTimeInterval(-1500), peakW: 47.6, chargedWh: 13.2)
        fill(demo, input: 46, load: 12)

        for (name, model) in [("akku", live), ("laden", demo)] {
            for dark in [false, true] {
                render(DashboardView(model: model, style: .full), "\(name)-fenster-\(dark ? "dunkel" : "hell")", dark, dir)
                render(DashboardView(model: model, style: .compact), "\(name)-menue-\(dark ? "dunkel" : "hell")", dark, dir)
            }
        }
    }

    @MainActor static func fill(_ m: PowerModel, input: Double, load: Double) {
        let now = Date()
        m.history = (0..<3600).map { i in
            let wobble = sin(Double(i) / 9) * 2.0 + Double.random(in: -0.6...0.6)
            let l = max(2, load + wobble + (i % 97 < 12 ? 8 : 0) + (i % 900 < 200 ? 10 : 0))
            let inp = input > 1 ? input + wobble * 0.5 : 0
            return PowerSample(time: now.addingTimeInterval(Double(i - 3599)), inputW: inp, systemW: l, batteryW: inp - l)
        }
    }

    @MainActor static func render(_ view: some View, _ name: String, _ dark: Bool, _ dir: URL) {
        let content = view
            .background(dark ? Color(white: 0.15) : Color(white: 0.96))
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let cg = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
            print("Fehler:", name); return
        }
        try! png.write(to: dir.appendingPathComponent(name + ".png"))
        print("geschrieben:", name)
    }
}
