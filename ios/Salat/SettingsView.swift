import SwiftUI
import UIKit
import CoreLocation

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var draft: Preferences
    @State private var name: String
    @State private var selectsCity = false
    @AppStorage(Look.backdropKey) private var backdrop = Look.Backdrop.plain.rawValue
    @AppStorage(Look.panesKey) private var panes = Look.Panes.solid.rawValue
    @AppStorage(Look.rowKey) private var rowPattern = Look.RowPattern.subtle.rawValue
    @AppStorage(QiblaStyle.key) private var qibla = QiblaStyle.edge.rawValue
    let status: NotificationScheduler.Status
    let here: City?
    let save: (Preferences, String) -> Void

    init(preferences: Preferences, name: String, status: NotificationScheduler.Status, here: City?,
         save: @escaping (Preferences, String) -> Void) {
        _draft = State(initialValue: preferences)
        _name = State(initialValue: name)
        self.status = status
        self.here = here
        self.save = save
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Location") {
                    Button {
                        selectsCity = true
                    } label: {
                        LabeledContent("City", value: draft.city?.name ?? "Choose city")
                    }
                }
                Section("Calculation") {
                    choice("Method", selection: $draft.method, values: CalculationMethod.allCases)
                    choice("Asr convention", selection: $draft.asr, values: AsrConvention.allCases)
                    choice("High latitudes", selection: $draft.highLatitude, values: HighLatitudeRule.allCases)
                    choice("Isha ends at", selection: $draft.ishaEnd, values: IshaEnd.allCases)
                }
                Section {
                    Toggle("Prayer starts", isOn: $draft.starts)
                    Toggle("Prayer ends", isOn: $draft.ends)
                    if draft.ends {
                        Picker("End reminder", selection: $draft.endLead) {
                            Text("At the end").tag(0)
                            ForEach([5, 10, 15, 20, 30], id: \.self) { minutes in
                                Text("\(minutes) min before").tag(minutes)
                            }
                        }
                    }
                    if draft.wantsReminders {
                        if case .denied = status {
                            Button("Open iOS notification settings") {
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                            }
                        }
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    if draft.wantsReminders { Text(reminderStatus) }
                }
                Section {
                    Toggle("Show tahajjud", isOn: $draft.tahajjud)
                    if draft.tahajjud {
                        Toggle("Remind me when it begins", isOn: $draft.tahajjudReminder)
                        choice("The night ends at", selection: $draft.night, values: NightSpan.allCases)
                    }
                } header: {
                    Text("Tahajjud")
                } footer: {
                    Text(tahajjudNote)
                }
                Section {
                    Picker("Background", selection: $backdrop) {
                        ForEach(Look.Backdrop.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) }
                    }
                    Picker("Cards and rows", selection: $panes) {
                        ForEach(Look.Panes.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) }
                    }
                    Picker("Pattern on the current prayer", selection: $rowPattern) {
                        ForEach(Look.RowPattern.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) }
                    }
                } header: {
                    Text("Look")
                } footer: {
                    Text("These change straight away, without Save.")
                }
                Section("Qibla") {
                    Toggle("Show the qibla compass", isOn: Binding(get: { qibla != QiblaStyle.off.rawValue },
                                                                  set: { qibla = ($0 ? QiblaStyle.edge : .off).rawValue }))
                }
                Section {
                    TextField("Your name", text: $name).textContentType(.givenName)
                } header: {
                    Text("Family and friends")
                } footer: {
                    Text("Shown to the people in your circles.")
                }
                Section("About") {
                    Link("Prayer time conventions: PrayTimes", destination: URL(string: "https://praytimes.org/docs/methods")!)
                }
                .font(.footnote)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        save(draft, name)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(draft.city == nil && (draft.starts || draft.ends))
                }
            }
        }
        .sheet(isPresented: $selectsCity) {
            CityPicker(here: here) { draft.city = $0 }
        }
    }

    /// Says what the choice does, with tonight's time for the option picked.
    private var tahajjudNote: String {
        var note = "Shows the last third of the night. Tahajjud can be prayed any time after Isha; it never counts as missed."
        guard draft.tahajjud, let city = draft.city,
              let night = Tahajjud(now: .now, schedule: PrayerCore.cache(now: .now, preferences: draft, city: city), night: draft.night)
        else { return note }
        note += " The night starts at sunset. Counting it to Fajr is the more common way and starts the last third earlier; counting it to sunrise starts it later."
        note += " With this choice it begins at \(Clock.time(night.start, in: city.timeZone)) tonight."
        return note
    }

    private var reminderStatus: String {
        switch status {
        case .off, .permissionRequired: "Allow notifications when you save to get prayer reminders."
        case .denied: "Allow notifications for Salat in iOS Settings."
        case .noTimes: "No upcoming reminders are available for this calculation."
        case .scheduled(let last):
            "Scheduled through \(last.formatted(.dateTime.month(.abbreviated).day())). Open the app to refresh."
        case .failed: "Some reminders could not be scheduled. Open the app again to retry."
        }
    }

    private func choice<T: PrayerChoice>(_ title: String, selection: Binding<T>, values: [T]) -> some View {
        Picker(title, selection: selection) {
            ForEach(values, id: \.self) { Text($0.label).tag($0) }
        }
    }
}

struct CityPicker: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [City] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var searching = false
    @State private var message: String?
    var here: City?
    let select: (City) -> Void

    private static let suggestions: [City] = [
        City(name: "Amsterdam", region: "Netherlands", latitude: 52.3676, longitude: 4.9041, zone: "Europe/Amsterdam"),
        City(name: "London", region: "United Kingdom", latitude: 51.5072, longitude: -0.1276, zone: "Europe/London"),
        City(name: "Mecca", region: "Saudi Arabia", latitude: 21.4225, longitude: 39.8262, zone: "Asia/Riyadh"),
        City(name: "New York", region: "United States", latitude: 40.7128, longitude: -74.0060, zone: "America/New_York"),
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("City or city, country", text: $query)
                            .textContentType(.addressCity)
                            .submitLabel(.search)
                            .onSubmit(search)
                        Button("Search", action: search)
                            .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                if searching {
                    ProgressView("Searching")
                }
                if let message {
                    Text(message).foregroundStyle(.secondary)
                }
                if let here, query.isEmpty {
                    Section("Where you are now") { cityRows([here]) }
                }
                if !results.isEmpty {
                    Section("Search results") { cityRows(results) }
                } else if query.isEmpty {
                    Section("Suggestions") { cityRows(Self.suggestions) }
                }
            }
            .navigationTitle("Choose city")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onChange(of: query) { _, _ in
                searchTask?.cancel()
                searching = false
                results = []
                message = nil
            }
            .onDisappear { searchTask?.cancel() }
        }
    }

    private func cityRows(_ cities: [City]) -> some View {
        ForEach(cities) { city in
            Button {
                select(city)
                dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(city.name).foregroundStyle(.primary)
                    Text(city.region).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func search() {
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        searchTask?.cancel()
        searching = true
        results = []
        message = nil
        searchTask = Task {
            let geocoder = CLGeocoder()
            do {
                let matches = try await withTaskCancellationHandler {
                    try await geocoder.geocodeAddressString(name)
                } onCancel: {
                    geocoder.cancelGeocode()
                }
                guard !Task.isCancelled else { return }
                var seen = Set<String>()
                results = matches.compactMap { place in
                    guard let point = place.location?.coordinate, let zone = place.timeZone,
                          let city = place.locality ?? place.name else { return nil }
                    let region = [place.administrativeArea, place.country].compactMap { $0 }.joined(separator: ", ")
                    let result = City(name: city, region: region, latitude: point.latitude,
                                      longitude: point.longitude, zone: zone.identifier)
                    return seen.insert(result.id).inserted ? result : nil
                }
                if results.isEmpty { message = "No cities found. Try adding a country or region." }
            } catch {
                guard !Task.isCancelled else { return }
                if (error as? CLError)?.code == .geocodeFoundNoResult {
                    message = "No cities found. Try adding a country or region."
                } else {
                    message = "City search is unavailable. Check your connection and try again."
                }
            }
            searching = false
        }
    }
}
