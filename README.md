# Dayline

Eine schlanke, native macOS-Leiste für deinen Tag, nachgebaut nach dem Vorbild von daybar.io. Sie zeigt deine heutigen Termine aus Apple Kalender in einer schmalen Leiste am Bildschirmrand, mit roter Jetzt-Linie. Auf Wunsch steht der aktuelle oder nächste Termin auch in der Menüleiste.

## Funktionen

- **Apple Kalender (EventKit):** Alle Konten, die in Kalender.app eingerichtet sind, also iCloud, Google, Exchange usw. In den Einstellungen wählst du per Häkchen, welche Kalender gemeinsam in der Leiste erscheinen. Neu hinzugefügte Kalender sind standardmäßig an.
- **Leiste immer im Vordergrund**, auf allen Spaces und auch über Vollbild-Apps.
- **Position:** linker Rand, rechter Rand oder frei. Zum Verschieben die Leiste mit der Maus ziehen. Lässt du sie nahe an einem Rand los, dockt sie dort an.
- **Ein-/Ausblenden** über das Menüleisten-Symbol oder global mit **⌃⌥⌘B**.
- **Rote Jetzt-Linie** mit Uhrzeit, rückt jede Minute weiter.
- **Vergangene Termine** werden grau. Der laufende Termin bekommt einen weißen Rahmen.
- **Überschneidende Termine** stehen nebeneinander, wie in Kalender.app.
- **Hover** über einen Termin zeigt Titel und Uhrzeit vollständig. Ein **Doppelklick** öffnet Kalender.app.
- **Menüleiste (optional):** `Standup · noch 23 Min` während eines Termins, sonst `Mittagessen in 1 Std 5 Min`. Ignoriert werden ganztägige Termine, Termine ab 24 Stunden Länge (Kalender.app zeigt diese ebenfalls als ganztägig), abgesagte Termine und solche, die du abgelehnt hast.
- **Tagesbereich** einstellbar, Standard 7–22 Uhr. Termine außerhalb davon und die aktuelle Uhrzeit erweitern die Leiste automatisch, die rote Linie bleibt also immer sichtbar.
- Optional **beim Anmelden starten**.

## Ressourcen

Gemessen im Demo-Modus über 60 s auf Apple Silicon: **20–26 MB Speicher-Footprint, 0,0 % CPU im Leerlauf, 0,13 s CPU-Zeit in der ersten Minute** inklusive Start, 3–4 Idle-Wakeups.

Darum ist Dayline so sparsam:

- reines AppKit, die Leiste wird von Hand gezeichnet, kein Web-View und kein Electron
- ein einziger Timer, der genau zur vollen Minute feuert, statt ständig zu pollen
- Termine werden nur neu geladen, wenn sich der Kalender ändert (`EKEventStoreChanged`), ein neuer Tag beginnt, der Mac aufwacht oder sich die Zeitzone ändert
- sind Leiste und Menüleisten-Text beide aus, läuft gar kein Timer

## Bauen und starten

Du brauchst nur die Xcode Command Line Tools (`xcode-select --install`), kein Xcode und keine weiteren Abhängigkeiten. Alles, was der Build erzeugt, inklusive Compiler-Cache, landet in `build/`.

```bash
./build.sh
```

```bash
open build/Dayline.app
```

Beim ersten Start fragt macOS nach dem Kalenderzugriff. Danach erscheint das Symbol in der Menüleiste, und über **Einstellungen…** wählst du deine Kalender aus.

Wenn du die App dauerhaft nutzen willst, legt dieser Befehl sie nach `~/Applications`. Das ist optional:

```bash
./build.sh install
```

### Ausprobieren ohne Kalenderzugriff

```bash
build/Dayline.app/Contents/MacOS/Dayline --demo
```

Der Demo-Modus nutzt Beispieltermine und eine eigene Einstellungs-Domain (`local.dayline.demo`). Du beendest ihn über das Menüleisten-Symbol › „Dayline beenden“.

Die Leiste lässt sich auch als PNG rendern, ohne dass ein Fenster aufgeht:

```bash
build/Dayline.app/Contents/MacOS/Dayline --snapshot /tmp/bar.png --now 10:20 --hover "Standup" --size 130x900
```

### Tests

```bash
./build.sh test
```

Assert-basierter Selbsttest der Kernlogik in `Sources/DayModel.swift`: Spaltenlayout bei Überschneidungen, sichtbarer Tagesbereich inklusive Mitternacht, Menüleisten-Text und Dauerformat.

## Gut zu wissen

- **Ad-hoc-Signatur:** Der Build wird lokal ohne Developer-Zertifikat signiert. Nach einem Neu-Build kann macOS den Kalenderzugriff erneut abfragen, oder du musst ihn unter Systemeinstellungen › Datenschutz & Sicherheit › Kalender neu erlauben.
- **Montserrat:** Ist die Schrift installiert, nutzt die Leiste sie, sonst die Systemschrift. Die Farben sind LAUNCH-Dunkelblau `#000323` und -Hellblau `#a6ddff`.
- **Mehrere Bildschirme:** Die Leiste erscheint immer auf dem Hauptbildschirm, also dem mit der Menüleiste.
- **Ausgelassen**, weil nicht angefragt: Termine per Drag verschieben, Erinnerungen, Meeting-Link-Popups, eigene Themes, konfigurierbarer Hotkey.

## Entfernen

1. Dayline beenden. War „Beim Anmelden starten“ aktiv, den Schalter vorher in den Einstellungen ausschalten.
2. Den Projektordner und, falls installiert, `~/Applications/Dayline.app` löschen.
3. Einstellungen entfernen:

```bash
defaults delete local.dayline
```

```bash
defaults delete local.dayline.demo
```

4. Den Kalenderzugriff zurücksetzen:

```bash
tccutil reset Calendar local.dayline
```

## Aufbau

| Datei | Aufgabe |
| --- | --- |
| `Sources/App.swift` | Einstieg, AppDelegate, Minuten-Timer, Menü, Einstellungsfenster, `--snapshot` |
| `Sources/DayModel.swift` | Reine Logik: Spaltenlayout, Tagesbereich, Menüleisten-Text (getestet) |
| `Sources/BarView.swift` | Zeichnet die Leiste (Stundenraster, Termine, Jetzt-Linie, Hover-Karte), Maus |
| `Sources/BarController.swift` | Schwebendes Panel, Andocken links/rechts/frei, Ziehen und Einrasten |
| `Sources/CalendarService.swift` | EventKit: Zugriff, Kalenderliste, Termine |
| `Sources/StatusController.swift` | Menüleisten-Symbol und -Text |
| `Sources/Settings.swift`, `SettingsView.swift` | Einstellungen (UserDefaults) und SwiftUI-Fenster |
| `Sources/HotKey.swift` | Globaler Hotkey über Carbon, ohne Bedienungshilfen-Berechtigung |
