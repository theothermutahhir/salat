import SwiftUI

/// Procedural geometric patterns in the manner of Islamic tilework.
///
/// Every pattern is grown the same way (Hankin's "polygons in contact"): take
/// a tiling of regular polygons, and from the middle of each edge send two
/// lines inward at a contact angle until they meet their neighbours. Each
/// polygon becomes a star, and the gaps between stars form the second motif.
/// The tiling and the angle are the only inputs, so a prayer and a day can
/// each have their own pattern.
enum Tiling: CaseIterable {
    case squares, hexagons, octagons
}

enum StarGeometry {
    /// The star inside a regular polygon with `sides` edges.
    static func star(center: CGPoint, apothem: CGFloat, sides: Int, rotation: CGFloat = 0, angle: CGFloat) -> Path {
        let step = 2 * CGFloat.pi / CGFloat(sides)
        let inner = apothem * cos(angle) / cos(.pi / CGFloat(sides) - angle)
        var path = Path()
        for index in 0..<sides {
            let a = rotation + CGFloat(index) * step
            let b = a + step / 2
            let edge = CGPoint(x: center.x + apothem * cos(a), y: center.y + apothem * sin(a))
            if index == 0 { path.move(to: edge) } else { path.addLine(to: edge) }
            path.addLine(to: CGPoint(x: center.x + inner * cos(b), y: center.y + inner * sin(b)))
        }
        path.closeSubpath()
        return path
    }

    /// The stars covering a rectangle, in two groups to colour differently.
    static func stars(_ tiling: Tiling, in size: CGSize, tile: CGFloat, angle: CGFloat) -> (first: Path, second: Path) {
        var first = Path(), second = Path()
        let columns = Int(size.width / tile) + 2, rows = Int(size.height / tile) + 2
        switch tiling {
        case .squares:
            for row in 0..<rows {
                for column in 0..<columns {
                    let shape = star(center: CGPoint(x: CGFloat(column) * tile, y: CGFloat(row) * tile),
                                    apothem: tile / 2, sides: 4, angle: angle)
                    if (row + column).isMultiple(of: 2) { first.addPath(shape) } else { second.addPath(shape) }
                }
            }
        case .hexagons:
            let apothem = tile / 2, rise = sqrt(3) * apothem
            for row in 0..<(Int(size.height / rise) + 2) {
                for column in 0..<columns {
                    let x = CGFloat(column) * tile + (row.isMultiple(of: 2) ? 0 : apothem)
                    let shape = star(center: CGPoint(x: x, y: CGFloat(row) * rise), apothem: apothem, sides: 6, angle: angle)
                    if row.isMultiple(of: 2) { first.addPath(shape) } else { second.addPath(shape) }
                }
            }
        case .octagons:
            let side = tile * tan(.pi / 8)
            for row in 0..<rows {
                for column in 0..<columns {
                    let x = CGFloat(column) * tile, y = CGFloat(row) * tile
                    first.addPath(star(center: CGPoint(x: x, y: y), apothem: tile / 2, sides: 8, angle: angle))
                    second.addPath(star(center: CGPoint(x: x + tile / 2, y: y + tile / 2), apothem: side / 2, sides: 4,
                                        rotation: .pi / 4, angle: min(angle, .pi / 2.4)))
                }
            }
        }
        return (first, second)
    }
}

struct PatternStyle: Equatable {
    var tiling: Tiling
    /// Contact angle in degrees. Around 45 gives fat stars, around 75 thin ones.
    var degrees: CGFloat
    var tile: CGFloat = 62

    /// Each prayer has its own tiling; the angle drifts a little from day to day.
    static func of(_ prayer: Prayer, day: Int32) -> PatternStyle {
        let drift = CGFloat(abs(Int(day)) % 7) * 2 - 6
        return switch prayer {
        case .fajr: PatternStyle(tiling: .hexagons, degrees: 56 + drift, tile: 56)
        case .dhuhr: PatternStyle(tiling: .octagons, degrees: 60 + drift)
        case .asr: PatternStyle(tiling: .squares, degrees: 62 + drift, tile: 52)
        case .maghrib: PatternStyle(tiling: .octagons, degrees: 50 + drift, tile: 74)
        case .isha: PatternStyle(tiling: .hexagons, degrees: 68 + drift, tile: 66)
        }
    }
}

/// A patterned ground for cards: colour, stars over it, and a wash that keeps
/// text on the leading side readable.
struct PatternBackground: View {
    let style: PatternStyle
    let color: Color
    var strength: Double = 0.26

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            let stars = StarGeometry.stars(style.tiling, in: size, tile: style.tile, angle: style.degrees * .pi / 180)
            context.fill(stars.first, with: .color(.white.opacity(strength * 0.55)))
            context.fill(stars.second, with: .color(Theme.second.opacity(strength * 0.9)))
            context.stroke(stars.first, with: .color(.white.opacity(min(1, strength * 1.6))), lineWidth: 1)
            context.stroke(stars.second, with: .color(.white.opacity(min(1, strength * 1.6))), lineWidth: 1)
        }
        .background(color)
        .overlay(LinearGradient(colors: [color.opacity(0.9), color.opacity(0.2)], startPoint: .leading, endPoint: .trailing))
        .accessibilityHidden(true)
    }
}
