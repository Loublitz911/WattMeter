# WattMeter

A small native macOS app that shows **how many watts your MacBook is charging with** and **how much power it is using right now** – similar to a charging manager, but for the Mac itself.

[Deutsch weiter unten ↓](#deutsch)

![WattMeter window](docs/screenshot.png)

## Features

- **Live charging power** from the power adapter, **total consumption** of the MacBook and the **power flowing into or out of the battery** – updated every second.
- **Detects a charger within about a second** of plugging it in (measured: the old macOS battery values took ~6 s).
- **Warns when a charger is too weak**: macOS still says "charging", but the battery is draining.
- **Battery temperature** (average of the three battery sensors).
- **Time left** calculated from the average consumption over the last 10 minutes – much steadier than the macOS estimate, which only looks at the last minute.
- Power adapter details: rated watts, negotiated USB‑C voltage/current, live voltage/current, peak power and energy charged since plugging in.
- Battery details: charge in mAh, design capacity, cycle count, voltage, current.
- History chart (2 min / 10 min / 1 h).
- **Menu bar item** showing the current consumption, with a compact popover (last hour).
- Optional start at login.
- **Notch widget:** with [Dynamic Notch](https://github.com/Loublitz911/DynamicNotch) the readings also appear in the MacBook notch (consumption, charging, time left, last hour).
- **Runs completely offline** – no network access, no analytics, nothing leaves your Mac. It only reads sensor values (read‑only).
- Languages: English, Deutsch, Español, Français, Italiano, Português, 简体中文, 日本語, 한국어.

## Requirements

| | |
|---|---|
| Mac | **MacBook with Apple silicon** (M1 or newer) |
| macOS | **14 Sonoma or newer** |

- Tested on a MacBook Pro with M4 Pro on macOS 27. Other Apple‑silicon MacBooks use the same sensors and should work; if a sensor is missing, the app falls back to the values macOS provides.
- **Intel Macs are not supported.**
- Desktop Macs (iMac, Mac mini, Mac Studio) have no battery – the app runs, but only shows a "No battery found" message.

## Installation

1. Download `WattMeter-x.y.z.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move **WattMeter.app** into your **Applications** folder.
3. Open it. Because the app is not signed with a paid Apple developer certificate, macOS blocks it the first time:
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the WattMeter message, then confirm.
   - Alternatively, in Terminal: `xattr -dr com.apple.quarantine /Applications/WattMeter.app`

### Build it yourself

You only need the Xcode Command Line Tools (`xcode-select --install`), not Xcode:

```bash
git clone https://github.com/Loublitz911/WattMeter.git
cd WattMeter
./build.sh            # builds build/WattMeter.app
./build.sh --install  # builds, copies to /Applications and starts it
```

A self‑built app is not blocked by Gatekeeper.

## Language

There is only one download – it contains all languages. WattMeter automatically uses the language of your Mac. If your Mac's language is not supported, the app is shown in English.

To use WattMeter in a different language than the rest of your Mac:

1. Open **System Settings → General → Language & Region**.
2. Under **Applications**, click **+**.
3. Choose **WattMeter** and the language you want, then click **Add**.
4. Quit and reopen WattMeter.

## How it works

- Fast values (input power, input voltage/current, battery voltage/current, battery temperature) are read from the Mac's **System Management Controller (SMC)**, which updates about once per second.
- Battery details (percentage, capacity, cycle count, adapter info) come from the battery controller (`AppleSmartBattery` in the IORegistry).
- macOS notifies the app immediately when a power adapter is connected or removed.

## Use the readings in other apps

WattMeter shares its readings locally with other apps on the same Mac – this is how the Wattmeter widget of [Dynamic Notch](https://github.com/Loublitz911/DynamicNotch) gets its data. Nothing leaves your Mac.

- **Every second** a distributed notification `io.github.loublitz911.wattmeter.live` is posted. Its `userInfo` contains `systemW`, `inputW`, `batteryW` (+ = charging), `batteryV`, `percent`, `plugged`, `charging`, `adapterW`, `batteryTempC`, `remainingWh`, `runtimeMinutes`, `runtimeAverageW`, `runtimeBasisMinutes` and `updated` (Unix time).
- **Every 30 seconds** the same values plus `history` – the last hour as 30‑second averages `[time, systemW, inputW, batteryW]` – are written to `~/Library/Application Support/WattMeter/live.json`.

## Adding a language

Copy `Resources/de.lproj/Localizable.strings` to `Resources/<language-code>.lproj/Localizable.strings`, translate the right‑hand texts and add the language code to `CFBundleLocalizations` in `build.sh`. Pull requests are welcome.

## License

[MIT](LICENSE)

---

<a name="deutsch"></a>

## Deutsch

WattMeter ist eine kleine Mac-App, die anzeigt, **mit wie viel Watt dein MacBook lädt** und **wie viel Strom es gerade verbraucht**.

**Funktionen:** Ladeleistung, Verbrauch und Akku-Leistung live (jede Sekunde), Erkennung des Netzteils in etwa 1 Sekunde, Warnung bei zu schwachem Netzteil, Akku-Temperatur, Restzeit aus dem Durchschnittsverbrauch der letzten 10 Minuten, Netzteil- und Akkudetails, Verlaufsdiagramm, Anzeige in der Menüleiste, Start beim Anmelden. Die App läuft komplett offline und liest nur Sensorwerte.

**Voraussetzungen:** MacBook mit Apple-Chip (M1 oder neuer) und macOS 14 oder neuer. Intel-Macs werden nicht unterstützt. Auf Macs ohne Akku (iMac, Mac mini) zeigt die App nur „Kein Akku gefunden“.

**Installation:**
1. `WattMeter-x.y.z.zip` aus dem [neuesten Release](../../releases/latest) laden und entpacken.
2. **WattMeter.app** in den Ordner **Programme** ziehen.
3. Öffnen. Da die App nicht mit einem kostenpflichtigen Apple-Entwicklerzertifikat signiert ist, blockiert macOS sie beim ersten Mal: **Systemeinstellungen → Datenschutz & Sicherheit** öffnen, nach unten scrollen und bei WattMeter auf **Trotzdem öffnen** klicken. Alternativ im Terminal: `xattr -dr com.apple.quarantine /Applications/WattMeter.app`

**Sprache:** Es gibt nur einen Download, darin sind alle Sprachen enthalten. WattMeter nimmt automatisch die Sprache deines Macs; wird sie nicht unterstützt, erscheint die App auf Englisch. Für eine andere Sprache nur in WattMeter:
1. **Systemeinstellungen → Allgemein → Sprache & Region** öffnen.
2. Unter **Apps** auf **+** klicken.
3. **WattMeter** und die gewünschte Sprache wählen, dann **Hinzufügen** klicken.
4. WattMeter beenden und neu öffnen.

**Im Notch:** Mit [Dynamic Notch](https://github.com/Loublitz911/DynamicNotch) erscheinen die Werte auch als Widget im Notch deines MacBooks. WattMeter gibt die Messwerte dafür nur lokal an andere Apps auf deinem Mac weiter (jede Sekunde als System-Nachricht, alle 30 Sekunden mit Verlauf in `~/Library/Application Support/WattMeter/live.json`).

**Selbst bauen:** Mit den Xcode-Befehlszeilenwerkzeugen (`xcode-select --install`) im Projektordner `./build.sh --install` ausführen.
