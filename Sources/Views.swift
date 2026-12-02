import SwiftUI
import Charts

enum DashboardStyle { case compact, full }

struct Tile: View {
    let title: String
    let icon: String
    let value: String
    let caption: String
    let tint: Color
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: large ? 32 : 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct DashboardView: View {
    @ObservedObject var model: PowerModel
    let style: DashboardStyle
    var openWindow: (() -> Void)? = nil
    @AppStorage("chartRange") private var range: ChartRange = .tenMin

    private var s: PowerState { model.state }
    private var isFull: Bool { style == .full }

    var body: some View {
        VStack(alignment: .leading, spacing: isFull ? 16 : 12) {
            if model.hasBattery {
                header
                tiles
                chartSection
                if isFull {
                    Divider()
                    details
                }
            } else {
                noBattery
            }
            Divider()
            footer
        }
        .padding(isFull ? 20 : 14)
        .frame(width: isFull ? 580 : 330)
        .fixedSize()
    }

    // MARK: Mac without battery

    private var noBattery: some View {
        VStack(spacing: 10) {
            Image(systemName: "battery.0percent")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(L("No battery found")).font(.headline)
            Text(L("WattMeter shows the charging power and consumption of a MacBook. This Mac has no built-in battery."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: Header

    private var batterySymbol: String {
        if s.plugged { return "battery.100percent.bolt" }
        switch s.percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private var barColor: Color {
        if s.plugged { return chargerTooWeak ? .orange : .green }
        return s.percent <= 20 ? .red : .accentColor
    }

    /// Charger is connected but supplies less than the MacBook uses.
    private var chargerTooWeak: Bool { s.plugged && s.batteryW < -0.5 }

    private var statusText: String {
        if !s.plugged { return L("On battery") }
        if chargerTooWeak { return L("Charger too weak") }
        if s.charging { return L("Charging") }
        if s.fullyCharged || s.percent >= 100 { return L("Full – running on power adapter") }
        return L("On power adapter – charging paused")
    }

    /// Time left: own estimate (average of the last 10 min), otherwise macOS; "full in" from macOS while charging.
    private var statusLine: String {
        guard !isFull else { return statusText }
        if let r = model.runtime { return LF("%1$@ · %2$@ left", statusText, durationText(r.minutes)) }
        if let m = s.minutesRemaining {
            return s.plugged ? LF("%1$@ · full in %2$@", statusText, durationText(m))
                             : LF("%1$@ · %2$@ left", statusText, durationText(m))
        }
        return statusText
    }

    private func thermometerSymbol(_ t: Double) -> String {
        t >= 40 ? "thermometer.high" : (t >= 30 ? "thermometer.medium" : "thermometer.low")
    }

    /// Normal up to 40 °C, orange above (macOS slows charging), red from 45 °C.
    private func temperatureColor(_ t: Double) -> Color {
        t >= 45 ? .red : (t >= 40 ? .orange : .primary)
    }

    private func headerMetric(_ title: String, _ value: String, icon: String, color: Color,
                              note: String? = nil) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(title)
                .font(isFull ? .caption : .caption2)
                .foregroundStyle(.secondary)
            Label(value, systemImage: icon)
                .font(isFull ? .title3.weight(.semibold) : .callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
            if let note {
                Text(note).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func temperatureMetric(_ t: Double) -> some View {
        headerMetric(L("Battery temperature"), num(t, 1) + " °C",
                     icon: thermometerSymbol(t), color: temperatureColor(t))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: batterySymbol)
                    .font(.system(size: isFull ? 30 : 22))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(barColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s.percent) %")
                        .font(isFull ? .title2.weight(.semibold) : .headline)
                        .monospacedDigit()
                    Text(statusLine).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if isFull {
                    HStack(alignment: .top, spacing: 22) {
                        if let t = s.batteryTempC { temperatureMetric(t) }
                        if let r = model.runtime {
                            headerMetric(L("Time left"), durationText(r.minutes), icon: "clock", color: .primary,
                                         note: LF("at avg. %1$@ (%2$@ min)", wattText(r.averageDrainW), String(r.basisMinutes)))
                                .help(L("Calculated from the battery's remaining charge and the average consumption over the last 10 minutes."))
                        } else if let m = s.minutesRemaining {
                            headerMetric(s.plugged ? L("Full in") : L("Time left"), durationText(m),
                                         icon: "clock", color: .primary, note: L("according to macOS"))
                        }
                    }
                } else if let t = s.batteryTempC {
                    temperatureMetric(t)
                }
            }
            if isFull {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(barColor)
                            .frame(width: g.size.width * CGFloat(min(max(s.percent, 0), 100)) / 100)
                    }
                }
                .frame(height: 6)
            }
            if chargerTooWeak {
                Label(LF("Charger too weak: it supplies %1$@, the MacBook needs %2$@.", wattText(s.inputW), wattText(s.systemW)),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Tiles

    private var batteryFlow: (icon: String, text: String, color: Color) {
        if s.batteryW > 0.1 { return ("arrow.down.to.line", L("flowing into the battery"), .blue) }
        if s.batteryW < -0.1 { return ("arrow.up.to.line", L("coming from the battery"), .red) }
        return ("pause.circle", L("battery idle"), .secondary)
    }

    private var tiles: some View {
        let input = Tile(title: L("Charging power"), icon: "powerplug.fill",
                         value: s.plugged ? wattText(s.inputW) : "–",
                         caption: s.plugged ? (s.adapterW.map { LF("Charger: max. %@", "\($0) W") } ?? L("Charger connected"))
                                            : L("No charger"),
                         tint: .green, large: isFull)
        let load = Tile(title: L("Consumption"), icon: "laptopcomputer",
                        value: wattText(s.systemW), caption: L("MacBook total"),
                        tint: .orange, large: isFull)
        let flow = batteryFlow
        let battery = Tile(title: L("Battery"), icon: flow.icon,
                           value: wattText(abs(s.batteryW)), caption: flow.text,
                           tint: flow.color, large: isFull)
        return Group {
            if isFull {
                HStack(spacing: 10) { input; load; battery }
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 8) { input; load }
                    battery
                }
            }
        }
    }

    // MARK: Chart

    private func legendItem(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private var chartSection: some View {
        let r: ChartRange = isFull ? range : .oneHour
        let now = model.history.last?.time ?? Date()
        let points = model.samples(for: r, now: now)
        let showInput = points.contains { $0.inputW > 0.5 }
        let peak = points.reduce(0) { max($0, $1.inputW, $1.systemW) }
        let yMax = max(10, (peak * 1.2 / 5).rounded(.up) * 5)
        let timeFormat: Date.FormatStyle = r == .twoMin ? .dateTime.hour().minute().second()
                                                        : .dateTime.hour().minute()

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                if showInput { legendItem(L("Charging power"), .green) }
                legendItem(L("Consumption"), .orange)
                Spacer()
                if isFull {
                    Picker(L("Time range"), selection: $range) {
                        ForEach(ChartRange.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                } else {
                    Text(L("Last hour")).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(points) { p in
                    if showInput {
                        LineMark(x: .value("Time", p.time), y: .value("Watt", p.inputW),
                                 series: .value("Series", "input"))
                            .foregroundStyle(Color.green)
                            .interpolationMethod(.monotone)
                    }
                    LineMark(x: .value("Time", p.time), y: .value("Watt", p.systemW),
                             series: .value("Series", "load"))
                        .foregroundStyle(Color.orange)
                        .interpolationMethod(.monotone)
                }
            }
            .chartXScale(domain: now.addingTimeInterval(-r.seconds)...now)
            .chartYScale(domain: 0...yMax)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: isFull ? 5 : 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: timeFormat)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                    AxisGridLine()
                    AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d)) W") } }
                }
            }
            .frame(height: isFull ? 170 : 115)
        }
    }

    // MARK: Details (window only)

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).monospacedDigit().lineLimit(1)
        }
        .font(.callout)
    }

    private var adapterMaxText: String {
        guard s.plugged, let w = s.adapterW else { return "–" }
        if let v = s.adapterMaxV, let a = s.adapterMaxA {
            return "\(w) W (\(num(v, 0)) V · \(num(a, 2)) A)"
        }
        return "\(w) W"
    }

    private var liveInputText: String {
        guard s.plugged, let v = s.inputV, let a = s.inputA else { return "–" }
        return "\(num(v, 1)) V · \(num(a, 2)) A"
    }

    private var peakText: String {
        guard s.plugged, let since = model.session.since else { return "–" }
        return LF("%1$@ since %2$@", wattText(model.session.peakW), clockText(since))
    }

    private var chargedText: String {
        guard s.plugged, let since = model.session.since else { return "–" }
        return LF("%1$@ since %2$@", num(model.session.chargedWh, 1) + " Wh", clockText(since))
    }

    private var chargeText: String {
        guard let c = s.chargeMah else { return "–" }
        if let f = s.fullMah { return "\(c) / \(f) mAh" }
        return "\(c) mAh"
    }

    private var details: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Power adapter")).font(.subheadline.weight(.semibold))
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                    row(L("Name"), s.plugged ? (s.adapterName.map(L) ?? "–") : "–")
                    row(L("Maximum"), adapterMaxText)
                    row(L("USB‑C now"), liveInputText)
                    row(L("Peak"), peakText)
                    row(L("Charged"), chargedText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                Text(L("Battery")).font(.subheadline.weight(.semibold))
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                    row(L("Charge"), chargeText)
                    row(L("Design capacity"), s.designMah.map { "\($0) mAh" } ?? "–")
                    row(L("Cycle count"), s.cycleCount.map(String.init) ?? "–")
                    row(L("Voltage"), num(s.batteryV, 2) + " V")
                    row(L("Current"), (s.batteryA > 0 ? "+" : "") + num(s.batteryA, 2) + " A")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 14) {
            if isFull {
                Toggle(L("Show in menu bar"), isOn: $model.showInMenuBar)
                Toggle(L("Open at login"), isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }))
                Spacer()
            } else {
                Button(L("Open window")) { openWindow?() }
                Spacer()
                Button(L("Quit")) { NSApp.terminate(nil) }
            }
        }
        .toggleStyle(.checkbox)
        .font(.caption)
    }
}
