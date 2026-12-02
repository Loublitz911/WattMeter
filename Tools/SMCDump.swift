// Entwickler-Werkzeug: listet SMC-Sensoren (Temperatur, Leistung, Spannung, Strom) mit aktuellem Wert.
import Foundation

@main
struct SMCDump {
    static func main() {
        guard let smc = SMC() else { print("SMC nicht erreichbar"); return }
        guard let count = smc.value("#KEY") else { print("#KEY nicht lesbar"); return }
        print("Schlüssel:", Int(count))
        let prefixes = CommandLine.arguments.dropFirst().isEmpty ? ["T", "P", "V", "I", "AC", "B", "CH", "D"]
                                                                  : Array(CommandLine.arguments.dropFirst())
        for i in 0..<UInt32(count) {
            guard let key = smc.key(at: i), prefixes.contains(where: { key.hasPrefix($0) }),
                  let info = smc.info(key), let v = smc.value(key) else { continue }
            print(key, info.type, String(format: "%.2f", v))
        }
    }
}
