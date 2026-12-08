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

enum Theme {
    static let paper = Color(light: 0xf7f4ec, dark: 0x0f1614)
    static let card = Color(light: 0xffffff, dark: 0x18211e)
    static let ink = Color(light: 0x1b2a26, dark: 0xeef3ee)
    static let muted = Color(light: 0x6a756f, dark: 0x93a09a)
    static let idle = Color(light: 0xe7ece4, dark: 0x1c2824)
    static let idleInk = Color(light: 0x31453e, dark: 0xc5d2cb)
    static let doneFill = Color(light: 0xd9eadf, dark: 0x1d3a30)
    static let doneInk = Color(light: 0x24624e, dark: 0x8fd6b8)
    static let now = Color(light: 0x1f4d41, dark: 0x2f7a66)
    static let nowLine = Color(light: 0xe0622a, dark: 0xff8a4d)
    static let warm = Color(light: 0xb4571a, dark: 0xffb070)
    static let sun = Color(hex: 0xffb84a)

    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .medium) -> Font {
        .system(style, design: .serif, weight: weight)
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
                    .fill(mask & prayer.bit != 0 ? Theme.doneInk : Theme.idle)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(mask.nonzeroBitCount) of 5 prayers done")
    }
}
