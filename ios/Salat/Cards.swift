import SwiftUI

struct AyahCard: View {
    let ayah: Ayah

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Ayah of the day").font(.subheadline.weight(.semibold))
                Spacer()
                ShareLink(item: "\(ayah.arabic)\n\n\(ayah.text)\n\(ayah.reference)") {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share this ayah")
            }
            Text(ayah.arabic)
                .font(.title2)
                .lineSpacing(10)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
            Text(ayah.text).font(Theme.serif(.body, weight: .regular))
            Text(ayah.reference).font(.caption).foregroundStyle(Theme.muted)
        }
        .card()
    }
}

/// How the people in your circles are doing today, with you among them.
struct FamilyCard: View {
    @EnvironmentObject private var circles: CircleStore
    @EnvironmentObject private var state: AppState
    let today: Int32
    let mine: UInt8
    let streak: Int
    let manage: () -> Void

    var body: some View {
        let others = circles.others(than: state.memberID)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Family and friends").font(.subheadline.weight(.semibold))
                Spacer()
                Button(others.isEmpty && circles.circles.isEmpty ? "Start a circle" : "Manage", action: manage)
                    .font(.subheadline)
            }
            if circles.circles.isEmpty {
                Text("Share a link and see each other's prayers and streaks for the day.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            } else {
                row(name: "You", mask: mine, streak: streak, tint: Theme.now)
                ForEach(others) { member in
                    // A day ahead or behind is a time zone, not a missed day.
                    row(name: member.name, mask: abs(member.day - today) <= 1 ? member.mask : 0,
                        streak: member.streak, tint: member.tint)
                }
                if others.isEmpty {
                    Text("Nobody has joined yet. Send them the link from Manage.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .card()
    }

    private func row(name: String, mask: UInt8, streak: Int, tint: Color) -> some View {
        HStack(spacing: 10) {
            Text(String(name.prefix(1)).uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(tint, in: Circle())
                .accessibilityHidden(true)
            Text(name).lineLimit(1)
            Spacer(minLength: 8)
            PrayerDots(mask: mask)
            Label("\(streak)", systemImage: "flame.fill")
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(streak > 0 ? Theme.warm : Theme.muted)
                .frame(minWidth: 44, alignment: .trailing)
                .accessibilityLabel("\(streak) day streak")
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
