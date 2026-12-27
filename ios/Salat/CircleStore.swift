import CloudKit
import SwiftUI

struct CircleMember: Identifiable, Equatable {
    let id: String
    var name: String
    var day: Int32
    var mask: UInt8
    var streak: Int
    var total: Int

    var tint: Color {
        let palette: [UInt32] = [0xc7694a, 0x4a7fc7, 0x3c9a7a, 0x8a63c9, 0xc79a2e, 0xc75a8a]
        return Color(hex: palette[Int(id.unicodeScalars.reduce(UInt32(0)) { $0 &* 31 &+ $1.value } % UInt32(palette.count))])
    }
}

struct PrayerCircle: Identifiable {
    let id: CKRecordZone.ID
    var title: String
    var owned: Bool
    var url: URL?
    var members: [CircleMember]
}

/// Circles of family and friends, kept in iCloud.
///
/// A circle is one shared CloudKit zone. Its owner makes it and shares a link;
/// anyone who opens the link joins. Each person writes a single record there:
/// their name, today's five checkmarks, how many prayers they have prayed in a row, and
/// their total.
/// Nothing else leaves the device, and there is no server of ours involved.
@MainActor
final class CircleStore: ObservableObject {
    static let shared = CircleStore()

    enum Status: Equatable { case idle, loading, ready, unavailable(String) }

    struct Mine: Equatable {
        var id: String
        var name: String
        var day: Int32
        var mask: UInt8
        var streak: Int
        var total: Int
    }

    @Published private(set) var circles: [PrayerCircle] = []
    @Published private(set) var status = Status.idle

    private static let prefix = "circle-"
    private static let memberType = "Member"
    /// Nil in the simulator builds made without signing, which have no iCloud entitlement.
    private var container: CKContainer? {
        #if targetEnvironment(simulator)
        return nil
        #else
        guard let id = Bundle.main.object(forInfoDictionaryKey: "SalatCloudContainer") as? String, !id.isEmpty else { return nil }
        return CKContainer(identifier: id)
        #endif
    }
    /// Why this person's line could not be written to a circle, when it could not.
    @Published private(set) var publishProblem: String?
    private var mine: Mine?
    private var published: Mine?

    func others(than id: String) -> [CircleMember] {
        var seen = Set([id])
        return circles.flatMap(\.members).filter { seen.insert($0.id).inserted }
            .sorted { ($0.streak, $0.name) > ($1.streak, $1.name) }
    }

    #if DEBUG
    /// Made-up people for the screenshots. The simulator has no iCloud to read real circles from.
    func showDemo(day: Int32) {
        let people: [(String, UInt8, Int)] = [("Maryam", 0b00111, 48), ("Yusuf", 0b00111, 21), ("Amina", 0b00011, 9)]
        circles = [PrayerCircle(id: CKRecordZone.ID(zoneName: "circle-demo"), title: "Family", owned: true, url: nil,
                                members: people.map { CircleMember(id: $0.0, name: $0.0, day: day, mask: $0.1, streak: $0.2, total: $0.2) })]
    }
    #endif

    /// Reads every circle this person owns or has joined.
    func refresh() async {
        guard let container else {
            status = .unavailable("Sign in to iCloud in Settings to use circles.")
            return
        }
        if circles.isEmpty { status = .loading }
        do {
            guard try await container.accountStatus() == .available else {
                status = .unavailable("Sign in to iCloud in Settings to use circles.")
                return
            }
            var found: [PrayerCircle] = []
            for (database, owned) in [(container.privateCloudDatabase, true), (container.sharedCloudDatabase, false)] {
                for zone in try await database.allRecordZones() where zone.zoneID.zoneName.hasPrefix(Self.prefix) {
                    found.append(try await read(zone.zoneID, in: database, owned: owned))
                }
            }
            circles = found.sorted { $0.title < $1.title }
            status = .ready
        } catch {
            status = .unavailable(Self.describe(error))
        }
    }

    /// Writes this person's line to every circle, when it has changed.
    func publish(_ value: Mine) async {
        mine = value
        guard let container, value != published, !circles.isEmpty else { return }
        var failed = false
        for circle in circles {
            let database = circle.owned ? container.privateCloudDatabase : container.sharedCloudDatabase
            let record = CKRecord(recordType: Self.memberType,
                                  recordID: CKRecord.ID(recordName: "member-\(value.id)", zoneID: circle.id))
            record["name"] = value.name.isEmpty ? "Someone" : value.name
            record["day"] = Int64(value.day)
            record["mask"] = Int64(value.mask)
            record["streak"] = Int64(value.streak)
            record["total"] = Int64(value.total)
            do {
                let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
                if case .failure(let error) = result.saveResults[record.recordID] {
                    failed = true
                    publishProblem = Self.detail(error)
                }
            } catch {
                failed = true
                publishProblem = Self.detail(error)
            }
        }
        if !failed {
            published = value
            publishProblem = nil
        }
    }

    /// Makes a circle and returns the link to send to people.
    func create(title: String) async throws -> URL {
        guard let container else { throw CKError(.notAuthenticated) }
        let database = container.privateCloudDatabase
        let zone = try await database.save(CKRecordZone(zoneName: Self.prefix + UUID().uuidString))
        let share = CKShare(recordZoneID: zone.zoneID)
        share[CKShare.SystemFieldKey.title] = title
        share.publicPermission = .readWrite
        // A zone without its share is a circle nobody can join, so it is removed again if the share fails.
        let url: URL
        do {
            let result = try await database.modifyRecords(saving: [share], deleting: [])
            switch result.saveResults[share.recordID] {
            case .success(let saved)?:
                guard let link = (saved as? CKShare)?.url else { throw CKError(.internalError) }
                url = link
            case .failure(let error)?: throw error
            case nil: throw CKError(.internalError)
            }
        } catch {
            _ = try? await database.deleteRecordZone(withID: zone.zoneID)
            await refresh()
            throw error
        }
        await reloadAndPublish()
        return url
    }

    /// Joins the circle behind a link the person opened.
    func accept(_ metadata: CKShare.Metadata) async {
        guard let container else { return }
        do {
            _ = try await container.accept(metadata)
            await reloadAndPublish()
        } catch {
            status = .unavailable(Self.describe(error))
        }
    }

    /// Leaving removes your line. Deleting your own circle removes it for everyone.
    func leave(_ circle: PrayerCircle) async {
        guard let container else { return }
        let database = circle.owned ? container.privateCloudDatabase : container.sharedCloudDatabase
        if !circle.owned, let mine {
            let id = CKRecord.ID(recordName: "member-\(mine.id)", zoneID: circle.id)
            _ = try? await database.modifyRecords(saving: [], deleting: [id])
        }
        _ = try? await database.deleteRecordZone(withID: circle.id)
        await refresh()
    }

    private func reloadAndPublish() async {
        await refresh()
        published = nil
        if let mine { await publish(mine) }
        await refresh()
    }

    private func read(_ zone: CKRecordZone.ID, in database: CKDatabase, owned: Bool) async throws -> PrayerCircle {
        var circle = PrayerCircle(id: zone, title: "Circle", owned: owned, url: nil, members: [])
        var token: CKServerChangeToken?
        var more = true
        while more {
            let page = try await database.recordZoneChanges(inZoneWith: zone, since: token)
            for result in page.modificationResultsByID.values {
                guard case .success(let change) = result else { continue }
                let record = change.record
                if let share = record as? CKShare {
                    circle.title = share[CKShare.SystemFieldKey.title] as? String ?? circle.title
                    circle.url = share.url
                } else if record.recordType == Self.memberType, record.recordID.recordName.hasPrefix("member-") {
                    circle.members.append(CircleMember(
                        id: String(record.recordID.recordName.dropFirst("member-".count)),
                        name: record["name"] as? String ?? "Someone",
                        day: Int32(truncatingIfNeeded: record["day"] as? Int64 ?? 0),
                        mask: UInt8(truncatingIfNeeded: record["mask"] as? Int64 ?? 0) & 31,
                        streak: Int(record["streak"] as? Int64 ?? 0),
                        total: Int(record["total"] as? Int64 ?? 0)))
                }
            }
            token = page.changeToken
            more = page.moreComing
        }
        return circle
    }

    private static func describe(_ error: Error) -> String {
        switch (error as? CKError)?.code {
        case .networkUnavailable, .networkFailure: "Circles need an internet connection."
        case .notAuthenticated: "Sign in to iCloud in Settings to use circles."
        case .quotaExceeded: "Your iCloud storage is full."
        default: "Circles are unavailable right now. Try again later. (\(detail(error)))"
        }
    }

    /// The error's code, to quote when reporting a problem.
    static func detail(_ error: Error) -> String {
        let ck = error as? CKError
        let partial = ck?.partialErrorsByItemID?.values.first.map { " / \(($0 as NSError).code)" } ?? ""
        return "iCloud error \((error as NSError).code)\(partial)"
    }
}

struct CircleSheet: View {
    @EnvironmentObject private var circles: CircleStore
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var title = "Family"
    @State private var working = false
    @State private var failed: String?
    @State private var leaving: PrayerCircle?

    var body: some View {
        NavigationStack {
            Form {
                if case .unavailable(let reason) = circles.status {
                    Section { Text(reason).foregroundStyle(.secondary) }
                } else {
                    Section {
                        TextField("Your name", text: $name)
                            .textContentType(.givenName)
                            .onSubmit { state.save(name: name) }
                    } header: {
                        Text("Shown to your circles")
                    } footer: {
                        Text("People in a circle see your name, today's five checkmarks and how many prayers you have prayed in a row.")
                    }
                    ForEach(circles.circles) { circle in
                        Section(circle.title) {
                            if circle.members.isEmpty {
                                Text("Nobody is in this circle yet.").foregroundStyle(.secondary)
                            }
                            ForEach(circle.members) { member in
                                LabeledContent(member.id == state.memberID ? "\(member.name) (you)" : member.name) {
                                    PrayerDots(mask: member.mask)
                                }
                            }
                            if let problem = circles.publishProblem {
                                Text("Your progress could not be sent. \(problem)").font(.footnote).foregroundStyle(.secondary)
                            }
                            if let url = circle.url {
                                ShareLink(item: url, message: Text("Join my prayer circle in Salah for the Distracted")) {
                                    Label("Invite with a link", systemImage: "person.badge.plus")
                                }
                            }
                            Button(circle.owned ? "Delete circle" : "Leave circle", role: .destructive) { leaving = circle }
                                .confirmationDialog(circle.owned ? "Delete this circle for everyone?" : "Leave this circle?",
                                                    isPresented: Binding(get: { leaving?.id == circle.id }, set: { if !$0 { leaving = nil } }),
                                                    titleVisibility: .visible) {
                                    Button(circle.owned ? "Delete circle" : "Leave circle", role: .destructive) {
                                        Task { await circles.leave(circle) }
                                    }
                                }
                        }
                    }
                    Section("New circle") {
                        TextField("Circle name", text: $title)
                        Button {
                            create()
                        } label: {
                            if working { ProgressView() } else { Text("Create circle") }
                        }
                        .disabled(working || title.trimmingCharacters(in: .whitespaces).isEmpty
                                  || name.trimmingCharacters(in: .whitespaces).isEmpty)
                        if let failed {
                            Text("The circle could not be created. Check your connection and try again. (\(failed))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Family and friends")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        state.save(name: name)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .task {
                name = state.name
                await circles.refresh()
            }
        }
    }

    private func create() {
        state.save(name: name)
        working = true
        failed = nil
        Task {
            do {
                _ = try await circles.create(title: title.trimmingCharacters(in: .whitespaces))
            } catch {
                failed = CircleStore.detail(error)
            }
            working = false
        }
    }
}
