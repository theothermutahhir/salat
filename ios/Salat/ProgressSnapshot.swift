import Foundation
import UIKit

struct ProgressSnapshot: Codable {
    static let group = "group.dev.salat.app"
    static let widgetKind = "PrayerTower"
    static let key = "prayerTowerSnapshot"

    let total: Int
    let today: Int
    let streak: Int
    let nextMidnight: Date

    static var empty: Self { .init(total: 0, today: 0, streak: 0, nextMidnight: .distantPast) }

    func at(_ date: Date) -> Self {
        guard date >= nextMidnight else { return self }
        return .init(total: total, today: 0, streak: 0, nextMidnight: .distantPast)
    }

    var currentLandmark: TowerMilestone? {
        TowerMilestone.all.last { $0.bricks <= total }
    }

    var nextLandmark: TowerMilestone? {
        TowerMilestone.all.first { $0.bricks > total }
    }

    var segmentProgress: Double {
        guard let nextLandmark else { return 1 }
        let start = currentLandmark?.bricks ?? 0
        return Double(total - start) / Double(nextLandmark.bricks - start)
    }
}

struct TowerMilestone: Decodable, Identifiable {
    let id: String
    let name: String
    let bricks: Int
    let credit: String
    let license: String
    let source: URL

    static let all: [Self] = {
        guard let asset = NSDataAsset(name: "TowerLandmarks") else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: asset.data)) ?? []
    }()
}
