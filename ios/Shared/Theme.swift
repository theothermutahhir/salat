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

/// Iznik tile colours: cobalt, turquoise and coral on a warm white.
enum Theme {
    static let paper = Color(light: 0xf5f2ea, dark: 0x0b1322)
    static let card = Color(light: 0xffffff, dark: 0x131f36)
    static let ink = Color(light: 0x14233b, dark: 0xeaf0fa)
    static let muted = Color(light: 0x5d6880, dark: 0x93a0b8)
    static let idle = Color(light: 0xebe8e0, dark: 0x17233a)
    static let idleInk = Color(light: 0x33405a, dark: 0xc3cde0)
    static let doneFill = Color(light: 0xcfebea, dark: 0x15393f)
    static let doneInk = Color(light: 0x0a6f6d, dark: 0x6fd9d3)
    static let primary = Color(light: 0x1d4fa3, dark: 0x2f66c4)
    static let second = Color(light: 0x0e9c99, dark: 0x27b8b2)
    static let accent = Color(light: 0xe4573d, dark: 0xff7a5c)
    static let sun = Color(hex: 0xf5b83d)
    static let onSun = Color(hex: 0x2a1c00)

    static let now = primary
    static let nowLine = accent
    static let warm = Color(light: 0xc9452c, dark: 0xff8a6e)

    /// Outfit, a geometric sans, scaled with Dynamic Type.
    static func font(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        let name = switch weight {
        case .semibold, .bold, .heavy, .black: "Outfit-SemiBold"
        case .medium: "Outfit-Medium"
        default: "Outfit-Regular"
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

    /// Each prayer has its own card colour and pattern.
    static func color(for prayer: Prayer) -> Color {
        switch prayer {
        case .fajr: Color(hex: 0x0e8f96)
        case .dhuhr: Color(hex: 0x1d4fa3)
        case .asr: Color(hex: 0x2a5fbf)
        case .maghrib: Color(hex: 0xc9472f)
        case .isha: Color(hex: 0x1a2a66)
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
                    .fill(mask & prayer.bit != 0 ? Theme.second : Theme.idle)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(mask.nonzeroBitCount) of 5 prayers done")
    }
}
