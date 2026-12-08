import SwiftUI

struct TowerView: View {
    let progress: ProgressSnapshot
    var compact = false

    private let accent = Color(red: 0.19, green: 0.40, blue: 0.32)

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 12) {
            HStack(spacing: 5) {
                Text("Prayer tower")
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Text("\(progress.total.formatted()) \(progress.total == 1 ? "brick" : "bricks")")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, compact ? 0 : 9)
                    .padding(.vertical, compact ? 0 : 5)
                    .foregroundStyle(compact ? Color.primary : accent)
                    .background(compact ? Color.clear : accent.opacity(0.10), in: Capsule())
            }
            if let current = progress.currentLandmark {
                currentCard(current)
            }
            if let next = progress.nextLandmark {
                nextRow(next)
                if !compact {
                    ProgressView(value: progress.segmentProgress)
                        .tint(accent)
                        .accessibilityLabel("Progress to the next landmark")
                }
            }
        }
    }

    private func currentCard(_ landmark: TowerMilestone) -> some View {
        photo(landmark, height: compact ? 56 : 180)
            .overlay(alignment: .bottomLeading) {
                LinearGradient(colors: [.clear, .black.opacity(0.86)],
                               startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    if !compact {
                        Text("Current landmark").font(.caption.weight(.semibold))
                    }
                    Text(landmark.name)
                        .font(.system(compact ? .caption : .title2, design: .serif, weight: .semibold))
                        .lineLimit(compact ? 1 : 2)
                }
                .foregroundStyle(.white)
                .padding(compact ? 5 : 13)
            }
            .clipShape(RoundedRectangle(cornerRadius: compact ? 7 : 13))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Current landmark, \(landmark.name)")
    }

    private func nextRow(_ landmark: TowerMilestone) -> some View {
        HStack(spacing: compact ? 5 : 10) {
            photo(landmark, height: compact ? 21 : 47)
                .frame(width: compact ? 25 : 55)
                .clipShape(RoundedRectangle(cornerRadius: compact ? 4 : 7))
            VStack(alignment: .leading, spacing: 1) {
                Text("Next")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(compact ? Color.secondary : accent)
                Text(landmark.name)
                    .font(compact ? .caption2.weight(.medium) : .subheadline.weight(.semibold))
                    .lineLimit(compact ? 1 : nil)
                if !compact {
                    Text("At \(landmark.bricks.formatted()) bricks")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func photo(_ landmark: TowerMilestone, height: CGFloat) -> some View {
        GeometryReader { proxy in
            Image(landmark.id)
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct TowerBackdrop: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.08, green: 0.23, blue: 0.19),
                                Color(red: 0.15, green: 0.35, blue: 0.30)],
                       startPoint: .bottomLeading, endPoint: .topTrailing)
    }
}
