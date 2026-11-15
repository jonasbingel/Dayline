import SwiftUI

struct CalendarInfo: Identifiable {
    let id: String
    let title: String
    let source: String
    let color: Color
}

/// Settings window content. Only loaded when the window is opened.
struct SettingsView: View {
    @ObservedObject var settings: Settings
    let calendars: [CalendarInfo]
    let hasAccess: Bool

    private var groups: [(String, [CalendarInfo])] {
        Dictionary(grouping: calendars, by: \.source)
            .map { ($0.key, $0.value.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }) }
            .sorted { $0.0.localizedCompare($1.0) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section("Kalender") {
                if !hasAccess {
                    Text("Kein Zugriff auf deine Kalender. Erlaube ihn unter Systemeinstellungen › Datenschutz & Sicherheit › Kalender.")
                        .foregroundStyle(.secondary)
                    Button("Systemeinstellungen öffnen") { CalendarService.openPrivacySettings() }
                }
                ForEach(groups, id: \.0) { source, cals in
                    Text(source).font(.caption).foregroundStyle(.secondary)
                    ForEach(cals) { cal in
                        Toggle(isOn: binding(for: cal.id)) {
                            HStack(spacing: 8) {
                                Circle().fill(cal.color).frame(width: 10, height: 10)
                                Text(cal.title)
                            }
                        }
                    }
                }
            }
            Section("Leiste") {
                Toggle("Leiste anzeigen", isOn: $settings.barVisible)
                Picker("Position", selection: $settings.edge) {
                    Text("Links").tag(Settings.Edge.left)
                    Text("Rechts").tag(Settings.Edge.right)
                    Text("Frei").tag(Settings.Edge.free)
                }
                .pickerStyle(.segmented)
                LabeledContent("Breite") {
                    Slider(value: $settings.width, in: Settings.widthRange)
                }
                Stepper("Tagesbeginn: \(settings.startHour) Uhr", value: $settings.startHour, in: 0...max(0, settings.endHour - 1))
                Stepper("Tagesende: \(settings.endHour) Uhr", value: $settings.endHour, in: min(24, settings.startHour + 1)...24)
                Text("Termine außerhalb dieser Zeit erweitern die Leiste automatisch. Leiste ziehen zum Verschieben, an einen Rand ziehen zum Andocken, Doppelklick öffnet Kalender.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Menüleiste") {
                Toggle("Aktuellen bzw. nächsten Termin anzeigen", isOn: $settings.showStatusText)
                Text("Zeigt den laufenden Termin mit Restdauer oder, wenn gerade keiner läuft, den nächsten mit der Zeit bis zum Beginn.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Allgemein") {
                Toggle("Beim Anmelden starten", isOn: $settings.launchAtLogin)
                if let error = settings.loginError { Text(error).font(.caption).foregroundStyle(.red) }
                LabeledContent("Leiste ein-/ausblenden", value: "⌃⌥⌘B")
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 600)
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { !settings.disabledCalendars.contains(id) },
            set: { on in
                if on { settings.disabledCalendars.remove(id) } else { settings.disabledCalendars.insert(id) }
            })
    }
}
