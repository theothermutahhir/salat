import SwiftUI

/// Procedural geometric patterns in the manner of Islamic tilework.
///
/// Every pattern is grown the same way (Hankin's "polygons in contact"): take
/// a tiling of regular polygons, and from the middle of each edge send two
/// lines inward at a contact angle until they meet their neighbours. Each
/// polygon becomes a star, and the star outlines join across tiles into bands
/// that cross the whole surface. The tiling, the angle and the amount of
/// detail are the inputs, so each prayer and each day has its own pattern.
enum Tiling: CaseIterable {
    case squares, hexagons, octagons
    /// Twelve-sided tiles with triangles between them.
    case rosettes
    /// Hexagons touching at their corners, with triangles between them.
    case weave
}

/// One regular polygon of a tiling.
struct Tile {
    var center: CGPoint
    var sides: Int
    var apothem: CGFloat
    var rotation: CGFloat = 0
    /// The small polygons that fill the gaps between the large ones.
    var filler = false
}

enum StarGeometry {
    /// The star inside a regular polygon. `scale` shrinks it about its centre.
    static func star(center: CGPoint, apothem: CGFloat, sides: Int, rotation: CGFloat = 0, angle: CGFloat,
                     scale: CGFloat = 1) -> Path {
        let step = 2 * CGFloat.pi / CGFloat(sides)
        let inner = apothem * cos(angle) / cos(.pi / CGFloat(sides) - angle)
        var path = Path()
        for index in 0..<sides {
            let a = rotation + CGFloat(index) * step
            let b = a + step / 2
            let edge = CGPoint(x: center.x + scale * apothem * cos(a), y: center.y + scale * apothem * sin(a))
            if index == 0 { path.move(to: edge) } else { path.addLine(to: edge) }
            path.addLine(to: CGPoint(x: center.x + scale * inner * cos(b), y: center.y + scale * inner * sin(b)))
        }
        path.closeSubpath()
        return path
    }

    static func star(_ tile: Tile, angle: CGFloat, scale: CGFloat = 1) -> Path {
        // Triangles cannot take a steep angle without collapsing.
        star(center: tile.center, apothem: tile.apothem, sides: tile.sides, rotation: tile.rotation,
             angle: tile.sides == 3 ? min(angle, 50 * .pi / 180) : angle, scale: scale)
    }

    /// The polygons covering a rectangle.
    static func tiles(_ tiling: Tiling, in size: CGSize, tile: CGFloat) -> [Tile] {
        var result: [Tile] = []
        let columns = Int(size.width / tile) + 2, rows = Int(size.height / tile) + 2

        /// Points of a triangular lattice, `tile` apart.
        func lattice(_ visit: (CGPoint) -> Void) {
            let rise = tile * sqrt(3) / 2
            for row in -1...(Int(size.height / rise) + 1) {
                for column in -1...columns {
                    visit(CGPoint(x: CGFloat(column) * tile + (row.isMultiple(of: 2) ? 0 : tile / 2), y: CGFloat(row) * rise))
                }
            }
        }
        /// The two triangles each lattice point owns.
        func triangles(at point: CGPoint, apothem: CGFloat) {
            for degrees in [30.0, 90.0] {
                let direction = CGFloat(degrees) * .pi / 180, reach = tile / sqrt(3)
                result.append(Tile(center: CGPoint(x: point.x + reach * cos(direction), y: point.y + reach * sin(direction)),
                                   sides: 3, apothem: apothem, rotation: direction + .pi, filler: true))
            }
        }

        switch tiling {
        case .squares:
            for row in 0..<rows {
                for column in 0..<columns {
                    result.append(Tile(center: CGPoint(x: CGFloat(column) * tile, y: CGFloat(row) * tile), sides: 4,
                                       apothem: tile / 2, filler: !(row + column).isMultiple(of: 2)))
                }
            }
        case .hexagons:
            lattice { result.append(Tile(center: $0, sides: 6, apothem: tile / 2)) }
        case .octagons:
            let side = tile * tan(.pi / 8)
            for row in 0..<rows {
                for column in 0..<columns {
                    let x = CGFloat(column) * tile, y = CGFloat(row) * tile
                    result.append(Tile(center: CGPoint(x: x, y: y), sides: 8, apothem: tile / 2))
                    result.append(Tile(center: CGPoint(x: x + tile / 2, y: y + tile / 2), sides: 4, apothem: side / 2,
                                       rotation: .pi / 4, filler: true))
                }
            }
        case .rosettes:
            lattice { point in
                result.append(Tile(center: point, sides: 12, apothem: tile / 2))
                triangles(at: point, apothem: tile * tan(.pi / 12) / (2 * sqrt(3)))
            }
        case .weave:
            lattice { point in
                result.append(Tile(center: point, sides: 6, apothem: tile * sqrt(3) / 4, rotation: .pi / 6))
                triangles(at: point, apothem: tile / (4 * sqrt(3)))
            }
        }
        return result
    }
}

struct PatternStyle: Equatable {
    var tiling: Tiling
    /// Contact angle in degrees. Around 45 gives fat stars, around 75 thin ones.
    var degrees: CGFloat
    var tile: CGFloat = 84
    /// How many smaller stars are drawn inside each large one.
    var detail = 2
    /// Width of the bands. Zero draws thin outlines instead.
    var band: CGFloat = 5

    /// Each prayer has its own tiling; the angle drifts a little from day to day.
    static func of(_ prayer: Prayer, day: Int32) -> PatternStyle {
        let drift = CGFloat(abs(Int(day)) % 7) * 2 - 6
        return switch prayer {
        case .fajr: PatternStyle(tiling: .hexagons, degrees: 58 + drift, tile: 70, detail: 1, band: 4)
        case .dhuhr: PatternStyle(tiling: .rosettes, degrees: 60 + drift)
        case .asr: PatternStyle(tiling: .octagons, degrees: 62 + drift, tile: 76)
        case .maghrib: PatternStyle(tiling: .weave, degrees: 54 + drift, tile: 92, detail: 3, band: 4)
        case .isha: PatternStyle(tiling: .rosettes, degrees: 70 + drift, tile: 100, detail: 3, band: 3.5)
        }
    }
}

/// A patterned ground for cards: colour, tiles, echoes inside the stars, bands
/// over the top, and a wash that keeps text on the leading side readable.
struct PatternBackground: View {
    let style: PatternStyle
    let color: Color
    var strength: Double = 0.3
    /// The colour of the stars and bands: white over a prayer's colour, darker over paper.
    var ink: Color = .white
    /// One colour only: no blue fills or gold lines.
    var mono = false

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            let angle = style.degrees * .pi / 180
            let tiles = StarGeometry.tiles(style.tiling, in: size, tile: style.tile)
            var large = Path(), small = Path(), goldEchoes = Path(), paleEchoes = Path(), hearts = Path()
            for tile in tiles {
                let star = StarGeometry.star(tile, angle: angle)
                if tile.filler { small.addPath(star) } else { large.addPath(star) }
                guard tile.sides >= 6, style.detail > 0 else { continue }
                for echo in 1...style.detail {
                    let inner = StarGeometry.star(tile, angle: angle, scale: 1 - CGFloat(echo) * 0.78 / CGFloat(style.detail + 1))
                    if echo.isMultiple(of: 2) { paleEchoes.addPath(inner) } else { goldEchoes.addPath(inner) }
                    if echo == style.detail { hearts.addPath(inner) }
                }
            }
            var outline = large
            outline.addPath(small)
            context.fill(large, with: .color(ink.opacity(strength * 0.5)))
            context.fill(small, with: .color((mono ? ink : Theme.second).opacity(strength * (mono ? 0.5 : 0.9))))
            context.fill(hearts, with: .color((mono ? ink : Theme.second).opacity(strength * (mono ? 0.4 : 0.8))))
            context.stroke(goldEchoes, with: .color((mono ? ink : Theme.sun).opacity(min(1, strength * 1.3))), lineWidth: 1)
            context.stroke(paleEchoes, with: .color(ink.opacity(min(1, strength * 1.3))), lineWidth: 1)
            if style.band > 0 {
                // A pale band with a dark core reads as ribbons crossing.
                let wide = StrokeStyle(lineWidth: style.band, lineJoin: .round)
                let core = StrokeStyle(lineWidth: max(0.6, style.band - 2.4), lineJoin: .round)
                context.stroke(outline, with: .color(ink.opacity(min(1, strength * 2.2))), style: wide)
                context.stroke(outline, with: .color(color), style: core)
            } else {
                context.stroke(outline, with: .color(ink.opacity(min(1, strength * 1.6))), lineWidth: 1)
            }
        }
        .background(color)
        .overlay(LinearGradient(colors: [color.opacity(0.94), color.opacity(0.15)], startPoint: .leading, endPoint: .trailing))
        .accessibilityHidden(true)
    }
}
