import AppKit
import QuartzCore
import SpaceTabsCore

/// One window image on the row.
@MainActor private final class CarouselCard {
    let layer = CALayer()
    private let clip = CALayer()
    private var image: CGImage?
    private var skeleton: CarouselSkeletonLayer?

    init(scale: CGFloat, skeleton: CarouselSkeletonLayer?) {
        self.skeleton = skeleton
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.45
        layer.shadowRadius = 28
        layer.shadowOffset = CGSize(width: 0, height: -12)
        clip.cornerRadius = 11
        clip.cornerCurve = .continuous
        clip.masksToBounds = true
        clip.contentsGravity = .resize
        clip.contentsScale = scale
        clip.minificationFilter = .trilinear
        layer.addSublayer(clip)
        if let skeleton { clip.addSublayer(skeleton.layer) }
    }

    func show(_ image: CGImage, fading: Bool) {
        guard image !== self.image else { return }
        if fading, let previous = self.image {
            let fade = CABasicAnimation(keyPath: "contents")
            fade.fromValue = previous
            fade.toValue = image
            fade.duration = 0.18
            clip.add(fade, forKey: "image")
        }
        self.image = image
        clip.contents = image
        skeleton?.layer.removeFromSuperlayer()
        skeleton = nil
    }

    /// Runs on every frame, inside a transaction without implicit animations.
    func place(_ frame: CGRect, opacity: Double, depth: CGFloat) {
        layer.isHidden = opacity <= 0
        guard !layer.isHidden else { return }
        let bounds = CGRect(origin: .zero, size: frame.size)
        layer.frame = frame
        layer.opacity = Float(opacity)
        layer.zPosition = depth
        layer.shadowPath = CGPath(roundedRect: bounds, cornerWidth: 11, cornerHeight: 11, transform: nil)
        clip.frame = bounds
        clip.contentsRect = crop(for: frame.size)
        skeleton?.place(bounds)
    }

    /// Fills the card without stretching and keeps the title bar in view.
    private func crop(for size: CGSize) -> CGRect {
        guard let image, size.width > 0, size.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let ratio = (CGFloat(image.width) / CGFloat(image.height)) / (size.width / size.height)
        return ratio < 1
            ? CGRect(x: 0, y: 1 - ratio, width: 1, height: ratio)
            : CGRect(x: (1 - 1 / ratio) / 2, y: 0, width: 1 / ratio, height: 1)
    }
}

/// Everything the user sees while windows move. All pictures belong to one row
/// that slides sideways. The real windows are arranged underneath and appear
/// when the overlay fades out.
@MainActor final class CarouselOverlay {
    private static let dimming = 0.42
    private let screen: NSScreen
    private let panel: NSPanel
    private let dim: NSPanel
    private let blur = NSVisualEffectView()
    private let backdrop = CALayer()
    private let shade = CALayer()
    private let canvas = CALayer()
    private(set) var visible = false
    private var revision = 0
    private var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // The whole picture is a function of these values.
    private var state: CarouselState
    private var stage: CGRect
    private var home: CGRect
    /// Slot at the middle of the row, or a point between two.
    private var position: CarouselSpring
    /// 0 with one window on stage, 1 with the row in view.
    private var pullBack = CarouselSpring(0, rate: 17)
    /// 0 with the window in its zone, 1 inside the carousel.
    private var presence = CarouselSpring(0, rate: 13)
    /// 0 at 80%, 1 at full screen.
    private var fill = CarouselSpring(0, rate: 14)
    private var aspects: [UUID: CarouselSpring] = [:]
    /// Real frames of windows that did not take the whole stage.
    private var enlarged: [UUID: CGRect] = [:]
    private var images: [UUID: CGImage] = [:]
    private let faces: [UUID: CarouselFace]
    private var cards: [Int: CarouselCard] = [:]

    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0

    init(
        screen: NSScreen, visibleFrame: CGRect, state: CarouselState, faces: [UUID: CarouselFace],
        clicked: @escaping () -> Void,
        topHovered: @escaping () -> Void
    ) {
        self.screen = screen
        self.state = state
        self.faces = faces
        aspects = faces.mapValues { CarouselSpring($0.aspect, rate: 14) }
        visibleArea = visibleFrame
        stage = CarouselGeometry.stage(in: visibleFrame, fillsScreen: false)
        home = stage
        position = CarouselSpring(Double(state.slot), rate: 12)
        panel = Self.makePanel(frame: screen.frame)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        let root = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        blur.frame = root.bounds
        blur.material = .fullScreenUI
        blur.blendingMode = .behindWindow
        blur.state = .active
        root.addSubview(blur)
        let stack = NSView(frame: root.bounds)
        stack.layer = canvas
        stack.wantsLayer = true
        root.addSubview(stack)
        for layer in [backdrop, shade] {
            layer.frame = root.bounds
            layer.zPosition = -100
            canvas.addSublayer(layer)
        }
        backdrop.contentsGravity = .resize
        shade.backgroundColor = NSColor.black.cgColor
        shade.opacity = 0
        panel.contentView = root
        dim = Self.makePanel(frame: screen.frame)
        dim.level = .normal
        dim.alphaValue = 0
        dim.contentView = CarouselDimView(
            frame: CGRect(origin: .zero, size: screen.frame.size), clicked: clicked, topHovered: topHovered)
    }
    private let visibleArea: CGRect

    private static func makePanel(frame: CGRect) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
        panel.setAccessibilityElement(false)
        return panel
    }

    private func immediately(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    // MARK: - Commands

    /// Covers the desktop with an identical picture before any real window moves.
    /// `entering` starts from the window's zone; otherwise it is already on stage.
    func appear(backdrop image: CGImage?, showing id: UUID, at frame: CGRect, entering: Bool) {
        revision += 1
        if entering { home = frame } else { enlarged[id] = frame }
        presence.jump(to: entering ? 0 : 1)
        pullBack.jump(to: 0)
        position.jump(to: Double(state.offset(of: id) + state.slot))
        immediately {
            backdrop.contents = image
            blur.isHidden = image != nil
        }
        visible = true
        render()
        panel.ignoresMouseEvents = false
        panel.alphaValue = image == nil ? 0 : 1
        panel.orderFrontRegardless()
        if image == nil { fade(panel, to: 1, duration: 0.14) }
        CATransaction.flush()
    }

    func enter() {
        presence.target = 1
        run()
    }

    /// Slides to the current window of `state` with its neighbours in view, and
    /// changes between 80% and full screen.
    func update(to state: CarouselState) {
        if state.fillsScreen != self.state.fillsScreen {
            enlarged.removeAll()
            fill.target = state.fillsScreen ? 1 : 0
        }
        if Double(state.slot) != position.target {
            position.target = Double(state.slot)
            pullBack.target = 1
        }
        self.state = state
        run()
    }

    /// Brings the centre picture to the frame its real window now has.
    func enlarge(_ id: UUID, to frame: CGRect) {
        enlarged[id] = frame
        pullBack.target = 0
        run()
    }

    func leave(to home: CGRect) {
        self.home = home
        presence.target = 0
        pullBack.target = 0
        run()
    }

    /// Windows closed: renumbers the row around the same place.
    func replace(_ state: CarouselState) {
        position.shift(by: Double(state.slot - self.state.slot))
        self.state = state
        for card in cards.values { card.layer.removeFromSuperlayer() }
        cards.removeAll()
        run()
    }

    func setImage(_ image: CGImage, for id: UUID) {
        images[id] = image
        let aspect = Double(image.width) / Double(max(1, image.height))
        if visible {
            aspects[id]?.target = aspect
        } else {
            aspects[id] = CarouselSpring(aspect, rate: 14)
        }
        for (slot, card) in cards where state.window(at: slot) == id { card.show(image, fading: visible) }
        run()
    }

    func updateBackdrop(_ image: CGImage?) {
        guard visible, let image, backdrop.contents != nil else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.25
        backdrop.add(fade, forKey: "image")
        immediately { backdrop.contents = image }
    }

    /// Waits until the pictures are close enough to their place to hand over.
    func settle(while current: () -> Bool) async {
        while link != nil, current(),
            ![pullBack, position, presence, fill].allSatisfy({ $0.settled(within: 0.006) })
        {
            do { try await Task.sleep(for: .milliseconds(8)) } catch { return }
        }
    }

    // MARK: - Frames

    private func run() {
        guard visible else { return }
        if reducesMotion {
            for spring in [\CarouselOverlay.position, \.pullBack, \.presence, \.fill] {
                self[keyPath: spring].jump(to: self[keyPath: spring].target)
            }
            aspects = aspects.mapValues { CarouselSpring($0.target, rate: 14) }
            render()
            return
        }
        guard link == nil, let view = panel.contentView else { return }
        lastTick = 0
        let link = view.displayLink(
            target: CarouselTicker { [weak self] in self?.tick($0) }, selector: #selector(CarouselTicker.tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func tick(_ link: CADisplayLink) {
        // After a missed frame, continue from where the picture was instead of jumping.
        let elapsed = lastTick == 0 ? link.duration : min(1 / 30, link.targetTimestamp - lastTick)
        lastTick = link.targetTimestamp
        position.advance(by: elapsed)
        pullBack.advance(by: elapsed)
        presence.advance(by: elapsed)
        fill.advance(by: elapsed)
        for id in aspects.keys { aspects[id]?.advance(by: elapsed) }
        render()
        if ([position, pullBack, presence, fill] + aspects.values).allSatisfy({ $0.settled(within: 0.0004) }) {
            stop()
        }
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    private func render() {
        let stage = CarouselGeometry.blend(
            stage, CarouselGeometry.stage(in: visibleArea, fillsScreen: true), fill.value)
        let origin = screen.frame.origin
        let placements = CarouselGeometry.row(
            position: position.value, pullBack: pullBack.value, count: state.windows.count, stage: stage,
            enlarged: { self.enlarged[self.state.window(at: $0)] ?? stage },
            aspect: { self.aspects[self.state.window(at: $0)]?.value ?? 1.5 })
        immediately {
            // Without a picture of the desktop, the shade also hides the windows moving behind the blur.
            shade.opacity = Float(
                (Self.dimming + 0.24 * pullBack.value) * presence.value + (backdrop.contents == nil ? 0.22 : 0))
            for placement in placements {
                let id = state.window(at: placement.slot)
                let centre = placement.slot == state.slot
                let card = card(placement.slot, showing: id)
                let frame =
                    centre ? CarouselGeometry.blend(home, placement.frame, presence.value) : placement.frame
                card.place(
                    frame.offsetBy(dx: -origin.x, dy: -origin.y),
                    opacity: centre ? max(placement.opacity, 1 - presence.value) : placement.opacity * presence.value,
                    depth: -abs(CGFloat(Double(placement.slot) - position.value)))
            }
            let slots = Set(placements.map(\.slot))
            for slot in cards.keys where !slots.contains(slot) {
                cards.removeValue(forKey: slot)?.layer.removeFromSuperlayer()
            }
        }
    }

    private func card(_ slot: Int, showing id: UUID) -> CarouselCard {
        if let card = cards[slot] { return card }
        let image = images[id]
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let scale = screen.backingScaleFactor
        let card = CarouselCard(
            scale: scale,
            skeleton: image == nil ? faces[id].map { CarouselSkeletonLayer(face: $0, dark: dark, scale: scale) } : nil)
        if let image { card.show(image, fading: false) }
        cards[slot] = card
        canvas.addSublayer(card.layer)
        return card
    }

    // MARK: - Real windows

    /// Puts the live shade directly below the enlarged window and reveals it.
    func reveal(windowNumber: UInt32?) {
        revision += 1
        let revision = revision
        // Without a window number the shade could cover the window, so leave it out.
        if let windowNumber {
            dim.alphaValue = Self.dimming
            dim.order(.below, relativeTo: Int(windowNumber))
        }
        visible = false
        panel.ignoresMouseEvents = true
        fade(panel, to: 0, duration: 0.16) { [weak self] in
            guard let self, self.revision == revision else { return }
            stop()
            panel.orderOut(nil)
            immediately { self.backdrop.contents = nil }
        }
    }

    /// The live shade is only useful while the real window is on stage.
    func hideShade() { dim.orderOut(nil) }

    func close(fading: Bool) {
        revision += 1
        visible = false
        panel.ignoresMouseEvents = true
        dim.orderOut(nil)
        stop()
        // The panels outlive this object until their fade ends.
        let panel = panel
        guard fading, panel.isVisible else {
            panel.close()
            dim.close()
            return
        }
        let dim = dim
        fade(panel, to: 0, duration: 0.16) {
            panel.close()
            dim.close()
        }
    }

    private func fade(
        _ panel: NSPanel, to alpha: CGFloat, duration: TimeInterval,
        completion: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = alpha
        } completionHandler: {
            Task { @MainActor in completion() }
        }
    }
}

/// A display link keeps its target alive, so it must not be the overlay itself.
@MainActor private final class CarouselTicker: NSObject {
    private let work: (CADisplayLink) -> Void
    init(_ work: @escaping (CADisplayLink) -> Void) { self.work = work }
    @objc func tick(_ link: CADisplayLink) { work(link) }
}

/// Darkens everything behind the enlarged window. A click on it leaves the carousel.
private final class CarouselDimView: NSView {
    private let clicked: () -> Void
    private let topHovered: () -> Void

    init(frame: CGRect, clicked: @escaping () -> Void, topHovered: @escaping () -> Void) {
        self.clicked = clicked
        self.topHovered = topHovered
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        let top = CGRect(
            x: 0, y: frame.height - CarouselGeometry.stripHeight, width: frame.width,
            height: CarouselGeometry.stripHeight)
        addTrackingArea(NSTrackingArea(rect: top, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Not loaded from a nib") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { clicked() }
    override func mouseEntered(with event: NSEvent) { topHovered() }
}
