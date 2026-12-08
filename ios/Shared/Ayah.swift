import Foundation

struct Ayah: Codable, Identifiable {
    let surah: Int
    let ayah: Int
    let name: String
    let arabic: String
    let text: String

    var id: String { "\(surah):\(ayah)" }
    var reference: String { "\(name) \(surah):\(ayah)" }

    static let all: [Ayah] = {
        guard let url = Bundle.main.url(forResource: "ayat", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Ayah].self, from: data)) ?? []
    }()

    /// The same verse for everyone on the same civil day.
    static func of(day: Int32) -> Ayah? {
        guard !all.isEmpty else { return nil }
        return all[abs(Int(day)) % all.count]
    }
}
