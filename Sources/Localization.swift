import Foundation

// Texts are looked up in Resources/<language>.lproj/Localizable.strings.
// The English text is the key, so English needs no translation file.

/// Translated text for `key`.
func L(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

/// Translated format string filled with already formatted values (`%1$@`, `%2$@`, …).
func LF(_ key: String, _ args: String...) -> String {
    String(format: L(key), arguments: args.map { $0 as CVarArg })
}

/// Number in the user's local format (e.g. "12,3" in German, "12.3" in English).
func num(_ value: Double, _ digits: Int) -> String {
    value.formatted(.number.precision(.fractionLength(digits)).grouping(.never))
}

func wattText(_ w: Double) -> String { num(w, abs(w) >= 100 ? 0 : 1) + " W" }

func clockText(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

func durationText(_ minutes: Int) -> String { String(format: "%d:%02d h", minutes / 60, minutes % 60) }
