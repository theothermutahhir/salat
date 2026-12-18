import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }

    /// The Watch is always dark, so it takes the dark value.
    init(light: UInt32, dark: UInt32) {
        #if os(watchOS)
        self.init(hex: dark)
        #else
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
        #endif
    }
}

/// Andalus colours: deep green, sky blue and coral on a cool white.
enum Theme {
    static let paper = Color(light: 0xf4f6f1, dark: 0x081614)
    static let card = Color(light: 0xffffff, dark: 0x10241f)
    static let ink = Color(light: 0x10302c, dark: 0xe6f3ee)
    static let muted = Color(light: 0x5a6e69, dark: 0x8fa8a1)
    static let idle = Color(light: 0xe6ebe5, dark: 0x142b26)
    static let idleInk = Color(light: 0x2c4540, dark: 0xbfd3cd)
    static let doneInk = Color(light: 0x1f6fa8, dark: 0x7cc4f2)
    static let primary = Color(light: 0x0f6b5c, dark: 0x1b8c78)
    static let second = Color(light: 0x2f8fd0, dark: 0x4aa8e6)
    static let accent = Color(light: 0xd9534f, dark: 0xff7a70)
    static let sun = Color(hex: 0xf2b632)
    static let onSun = Color(hex: 0x2a1c00)

    static let now = primary
    static let nowLine = accent
    static let warm = Color(light: 0xc2413d, dark: 0xff8a80)

    /// Jost, a geometric sans, scaled with Dynamic Type.
    static func font(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        let name = switch weight {
        case .semibold, .bold, .heavy, .black: "JostRoman-SemiBold"
        case .medium: "JostRoman-Medium"
        default: "JostRoman-Regular"
        }
        return .custom(name, size: size(style), relativeTo: style)
    }

    private static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 36
        case .title: 29
        case .title2: 23
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    /// Lighter accents keep labels and checkmarks readable on dark surfaces.
    static func prayerInk(_ prayer: Prayer) -> Color {
        switch prayer {
        case .fajr: Color(light: 0x155579, dark: 0x8dd6ff)
        case .dhuhr: Color(light: 0x794300, dark: 0xffcd76)
        case .asr: Color(light: 0x005a46, dark: 0x79e4bd)
        case .maghrib: Color(light: 0x922d29, dark: 0xffaaa0)
        case .isha: Color(light: 0x533187, dark: 0xd1b7ff)
        }
    }

    /// Each prayer has its own card colour and pattern.
    static func color(for prayer: Prayer) -> Color {
        switch prayer {
        case .fajr: Color(hex: 0x185e85)
        case .dhuhr: Color(hex: 0x905000)
        case .asr: Color(hex: 0x076551)
        case .maghrib: Color(hex: 0xa13835)
        case .isha: Color(hex: 0x553b88)
        }
    }
}

/// Five dots, one per prayer, filled when done.
struct PrayerDots: View {
    let mask: UInt8
    var size: CGFloat = 9

    var body: some View {
        HStack(spacing: size * 0.45) {
            ForEach(Prayer.allCases) { prayer in
                Circle()
                    .fill(mask & prayer.bit != 0 ? Theme.prayerInk(prayer) : Theme.idle)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(mask.nonzeroBitCount) of 5 prayers done")
    }
}
