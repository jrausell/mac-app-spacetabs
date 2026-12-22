import CoreGraphics
import Foundation
import Testing

@testable import SpaceTabsCore

@Test func carouselWrapsInBothDirectionsAndRefusesToMoveWithASingleWindow() throws {
    let ids = (0..<3).map { _ in UUID() }
    var state = try #require(CarouselState(windows: ids, current: ids[2]))
    #expect(state.step(1) && state.current == ids[0])
    #expect(state.step(-1) && state.current == ids[2])
    var single = try #require(CarouselState(windows: [ids[0]], current: ids[0]))
    #expect(!single.step(1) && single.current == ids[0])
    #expect(CarouselState(windows: ids, current: UUID()) == nil)
}

@Test func choosingAWindowTakesTheShorterSideAndTheRowNeverJumpsBack() throws {
    let ids = (0..<5).map { _ in UUID() }
    var state = try #require(CarouselState(windows: ids, current: ids[0]))
    #expect(ids.map { state.offset(of: $0) } == [0, 1, 2, -2, -1])
    let moved = state.select(ids[4])
    #expect(moved && state.slot == -1 && state.current == ids[4])
    let again = state.select(ids[4])
    #expect(!again)
    for _ in 0..<12 { _ = state.step(1) }
    #expect(state.slot == 11 && state.current == ids[1])
}

@Test func closingWindowsKeepsTheCurrentOneOrMovesToTheNextStillOpen() throws {
    let ids = (0..<4).map { _ in UUID() }
    let state = try #require(CarouselState(windows: ids, current: ids[1]))
    #expect(state.removing([ids[0]])?.current == ids[1])
    #expect(state.removing([ids[1]])?.current == ids[2])
    #expect(state.removing([ids[1], ids[2], ids[3]])?.current == ids[0])
    #expect(state.removing(Set(ids)) == nil)
}

@Test func theStageUsesEightyPercentAndLeavesRoomForTheStripOnLandscapeAndPortrait() {
    for visible in [
        CGRect(x: 0, y: 0, width: 2560, height: 1440), CGRect(x: -1080, y: -300, width: 1080, height: 1920),
        CGRect(x: 0, y: 60, width: 1440, height: 815),
    ] {
        let stage = CarouselGeometry.stage(in: visible, fillsScreen: false)
        #expect(visible.contains(stage))
        #expect(abs(stage.width / visible.width - 0.8) < 0.01 && abs(stage.height / visible.height - 0.8) < 0.01)
        #expect(CarouselGeometry.stage(in: visible, fillsScreen: true) == visible)
        if visible.height > 900 {
            #expect(!stage.intersects(CarouselGeometry.strip(in: visible, width: 900)))
        }
    }
}

@Test func theCarouselRowOnlyMovesSidewaysAndPassesEveryWindowThroughTheMiddle() {
    let stage = CGRect(x: 256, y: 132, width: 2048, height: 1152)
    let aspects = [0.9, 1.6, 0.6, 1.33]
    func row(_ position: Double, _ pullBack: Double) -> [CarouselPlacement] {
        CarouselGeometry.row(
            position: position, pullBack: pullBack, count: 4, stage: stage, enlarged: { _ in stage },
            aspect: { aspects[(($0 % 4) + 4) % 4] })
    }
    let centre = row(2, 0).first { $0.slot == 2 }?.frame ?? .zero
    #expect(
        stage.insetBy(dx: -0.001, dy: -0.001).contains(centre) && centre.contains(stage.insetBy(dx: 0.001, dy: 0.001)))
    var last: [Int: CGRect] = [:]
    for tick in 0...400 {
        let cards = row(-2 + Double(tick) / 100, 1)
        #expect(cards.allSatisfy { abs($0.frame.midY - stage.midY) < 0.001 })
        for (left, right) in zip(cards, cards.dropFirst()) { #expect(left.frame.maxX < right.frame.minX) }
        // Moving forward sends every picture to the left, by small steps and without jumps.
        for card in cards {
            if let previous = last[card.slot] {
                #expect(card.frame.midX < previous.midX && previous.midX - card.frame.midX < 30)
            }
        }
        last = Dictionary(uniqueKeysWithValues: cards.map { ($0.slot, $0.frame) })
    }
    // Several windows are in view while the row moves; only one when it stops.
    #expect(row(1, 1).filter { $0.opacity == 1 && $0.frame.maxX > 0 && $0.frame.minX < 2560 }.count >= 3)
    #expect(row(1, 0).filter { $0.opacity > 0 }.map(\.slot) == [1])
}

@Test func theCarouselSpringKeepsItsSpeedWhenTheTargetChangesAndDoesNotOvershoot() {
    var spring = CarouselSpring(0, rate: 13)
    spring.target = 1
    for _ in 0..<10 { spring.advance(by: 1 / 120) }
    let speed = spring.velocity
    spring.target = 4
    #expect(speed > 1 && spring.velocity == speed)
    var coarse = spring
    for _ in 0..<60 { spring.advance(by: 1 / 120) }
    for _ in 0..<15 { coarse.advance(by: 4 / 120) }
    #expect(abs(spring.value - coarse.value) < 0.0001 && spring.value < 4)
    for _ in 0..<120 { spring.advance(by: 1 / 120) }
    #expect(spring.value == 4 && spring.velocity == 0)
}

@Test func appOutlinesFitAnyWindowAndKeepTheSamePartsWhileTheyResize() {
    #expect(CarouselSkeleton(opensWebPages: true, category: "public.app-category.productivity") == .browser)
    #expect(CarouselSkeleton(opensWebPages: false, category: "public.app-category.music") == .media)
    #expect(CarouselSkeleton(opensWebPages: false, category: nil) == .document)
    for kind in [CarouselSkeleton.browser, .code, .chat, .media, .document] {
        let count = kind.blocks(in: CGSize(width: 1200, height: 800)).count
        for size in [
            CGSize(width: 2560, height: 1440), CGSize(width: 1080, height: 1920), CGSize(width: 320, height: 760),
            CGSize(width: 900, height: 260),
        ] {
            let blocks = kind.blocks(in: size)
            let window = CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5)
            #expect(blocks.count == count)
            #expect(blocks.allSatisfy { window.contains($0.frame) }, "\(kind) \(size)")
        }
    }
}
