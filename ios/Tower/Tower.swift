import SwiftUI
import UIKit

/// A landmark the Prayer Tower passes on its way up. One brick per prayer.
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

    static func current(for total: Int) -> Self? { all.last { $0.bricks <= total } }
    static func next(for total: Int) -> Self? { all.first { $0.bricks > total } }

    static func progress(for total: Int) -> Double {
        guard let next = next(for: total) else { return 1 }
        let start = current(for: total)?.bricks ?? 0
        return Double(total - start) / Double(next.bricks - start)
    }
}

struct TowerPhoto: View {
    let landmark: TowerMilestone

    var body: some View {
        GeometryReader { proxy in
            Image(landmark.id)
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
        }
        .accessibilityHidden(true)
    }
}

struct TowerCard: View {
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Prayer tower").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(total.formatted()) \(total == 1 ? "brick" : "bricks")")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.doneInk)
            }
            if let current = TowerMilestone.current(for: total) {
                TowerPhoto(landmark: current)
                    .frame(height: 150)
                    .overlay {
                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                    }
                    .overlay(alignment: .bottomLeading) {
                        Text(current.name)
                            .font(Theme.serif(.title3, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(12)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Current landmark, \(current.name)")
            }
            if let next = TowerMilestone.next(for: total) {
                ProgressView(value: TowerMilestone.progress(for: total))
                    .tint(Theme.doneInk)
                    .accessibilityLabel("Progress to the next landmark")
                Text("Next: \(next.name) at \(next.bricks.formatted()) bricks")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .card()
    }
}

extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.ink)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
