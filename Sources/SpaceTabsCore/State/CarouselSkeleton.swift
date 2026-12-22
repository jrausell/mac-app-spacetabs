import CoreGraphics
import Foundation

/// Outline of a window drawn in the carousel when its real picture is not available.
public enum CarouselSkeleton: Equatable, Sendable {
    case browser, code, chat, media, document

    public struct Block: Equatable, Sendable {
        public let frame: CGRect
        public let radius: CGFloat
        /// Uses the colour of the app instead of a neutral tone.
        public let accent: Bool
    }

    /// Chooses an outline from what the app declares about itself.
    public init(opensWebPages: Bool, category: String?) {
        guard !opensWebPages else {
            self = .browser
            return
        }
        switch category?.replacingOccurrences(of: "public.app-category.", with: "") {
        case "developer-tools": self = .code
        case "social-networking": self = .chat
        case "music", "video", "photography", "entertainment", "graphics-design": self = .media
        default: self = .document
        }
    }

    /// Frames from the top left. Every size keeps the same number of blocks, so
    /// a card can be laid out again on each frame of an animation.
    public func blocks(in size: CGSize) -> [Block] {
        let unit = min(1, max(0.4, min(size.width / 1200, size.height / 800)))
        let bar = 40 * unit
        let body = CGRect(x: 0, y: bar, width: size.width, height: max(0, size.height - bar))
        var result: [Block] = []
        func add(
            _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat = 5, accent: Bool = false
        ) {
            result.append(
                Block(
                    frame: CGRect(x: x, y: y, width: max(0, width), height: max(0, height)), radius: radius * unit,
                    accent: accent))
        }
        /// Rows of text inside an area, with varied but fixed lengths.
        func lines(
            _ count: Int, in area: CGRect, height: CGFloat = 10, indents: [CGFloat] = [0], accents: Set<Int> = []
        ) {
            let lengths: [CGFloat] = [0.86, 0.62, 0.94, 0.48, 0.78, 0.7, 0.36, 0.9, 0.56]
            let pitch = area.height / CGFloat(count)
            for row in 0..<count {
                let indent = indents[row % indents.count] * area.width
                add(
                    area.minX + indent, area.minY + CGFloat(row) * pitch, (area.width - indent) * lengths[row % 9],
                    min(height * unit, pitch * 0.6), accent: accents.contains(row))
            }
        }
        /// A tinted column with rows, returning the area at its right.
        func sidebar(_ share: CGFloat, rows: Int, avatars: Bool = false) -> CGRect {
            let width = size.width * share
            add(0, body.minY, width, body.height, radius: 0)
            let area = CGRect(x: 0, y: body.minY, width: width, height: body.height * 0.8)
                .insetBy(dx: width * 0.12, dy: 32 * unit)
            if avatars {
                let pitch = area.height / CGFloat(rows)
                let side = min(30 * unit, pitch * 0.7)
                for row in 0..<rows {
                    let y = area.minY + CGFloat(row) * pitch
                    add(area.minX, y, side, side, radius: side / unit / 2, accent: row == 0)
                    add(
                        area.minX + side * 1.4, y + side * 0.3, (area.width - side * 1.4) * (row % 2 == 0 ? 0.9 : 0.6),
                        side * 0.4)
                }
            } else {
                lines(rows, in: area, accents: [1])
            }
            return CGRect(x: width, y: body.minY, width: size.width - width, height: body.height)
                .insetBy(dx: (size.width - width) * 0.06, dy: 30 * unit)
        }

        switch self {
        case .browser:
            let tab = min(170 * unit, (size.width - 110 * unit) / 3.4)
            for index in 0..<3 {
                add(
                    90 * unit + CGFloat(index) * (tab + 8 * unit), bar * 0.24, tab, bar * 0.52, radius: 7,
                    accent: index == 0)
            }
            add(24 * unit, bar + 8 * unit, size.width - 48 * unit, 26 * unit, radius: 13)
            let page = body.insetBy(dx: size.width * 0.07, dy: 0)
            let top = bar + 64 * unit
            let hero = (size.height - top) * 0.36
            add(page.minX, top, page.width, hero, radius: 12)
            let gap = 20 * unit
            let column = (page.width - gap * 2) / 3
            for index in 0..<3 {
                let x = page.minX + CGFloat(index) * (column + gap)
                let y = top + hero + gap
                let height = (size.height - y) * 0.52
                add(x, y, column, height, radius: 10)
                lines(2, in: CGRect(x: x, y: y + height + 14 * unit, width: column, height: 44 * unit))
            }
        case .code:
            let editor = sidebar(0.2, rows: 9)
            lines(
                16, in: editor, height: 11, indents: [0, 0.05, 0.1, 0.1, 0.15, 0.1, 0.05, 0],
                accents: [0, 4, 9, 13])
        case .chat:
            let room = sidebar(0.28, rows: 7, avatars: true)
            let pitch = room.height / 6
            for (row, share) in ([0.52, 0.38, 0.46, 0.6, 0.34] as [CGFloat]).enumerated() {
                let mine = row % 2 == 1
                add(
                    mine ? room.maxX - room.width * share : room.minX, room.minY + CGFloat(row) * pitch,
                    room.width * share, pitch * 0.68, radius: 14, accent: mine)
            }
            add(room.minX, room.maxY - 30 * unit, room.width, 30 * unit, radius: 15)
        case .media:
            let library = sidebar(0.2, rows: 8)
            let gap = 18 * unit
            let width = (library.width - gap * 3) / 4
            let height = (library.height * 0.84 - gap) / 2
            for index in 0..<8 {
                add(
                    library.minX + CGFloat(index % 4) * (width + gap),
                    library.minY + CGFloat(index / 4) * (height + gap), width, height, radius: 10, accent: index == 0)
            }
            add(library.minX, library.maxY - 12 * unit, library.width, 6 * unit, radius: 3)
        case .document:
            let page = sidebar(0.26, rows: 8)
            add(page.minX, page.minY, page.width * 0.46, 24 * unit, radius: 7, accent: true)
            lines(
                12, in: CGRect(x: page.minX, y: page.minY + 52 * unit, width: page.width, height: page.height * 0.8))
        }
        return result
    }
}
