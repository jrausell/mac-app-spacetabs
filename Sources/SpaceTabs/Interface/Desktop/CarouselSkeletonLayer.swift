import AppKit
import QuartzCore
import SpaceTabsCore

/// The parts of an app that do not change between carousels.
private struct AppArtwork: Sendable {
    let icon: CGImage?
    let tint: CGColor
    let skeleton: CarouselSkeleton

    init(application url: URL, opensWebPages: Bool) {
        var area = CGRect(x: 0, y: 0, width: 512, height: 512)
        // The icon file has every size. The one from the running app can be small.
        icon = NSWorkspace.shared.icon(forFile: url.path).cgImage(forProposedRect: &area, context: nil, hints: nil)
        tint = (icon.flatMap(Self.averageColor) ?? .gray).cgColor
        skeleton = CarouselSkeleton(
            opensWebPages: opensWebPages,
            category: Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String)
    }

    private static func averageColor(_ image: CGImage) -> NSColor? {
        guard
            let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let pixel = context.data?.assumingMemoryBound(to: UInt8.self), pixel[3] > 0 else { return nil }
        let alpha = CGFloat(pixel[3])
        let color = NSColor(
            deviceRed: CGFloat(pixel[0]) / alpha, green: CGFloat(pixel[1]) / alpha, blue: CGFloat(pixel[2]) / alpha,
            alpha: 1)
        // White and black icons stay neutral. Other averages are dull, so they get more colour.
        guard color.saturationComponent > 0.08 else { return nil }
        return NSColor(
            deviceHue: color.hueComponent, saturation: min(0.75, color.saturationComponent * 1.8), brightness: 0.9,
            alpha: 1)
    }
}

/// How a window looks in the carousel before, or without, its picture.
@MainActor struct CarouselFace {
    private static var artworks: [URL: AppArtwork] = [:]
    let name: String
    let title: String
    let icon: CGImage?
    let skeleton: CarouselSkeleton
    let aspect: Double
    fileprivate let tint: CGColor

    init(snapshot: WindowSnapshot?) {
        name = snapshot?.appName ?? L10n.tr("Window")
        title = snapshot?.identity.title ?? ""
        let size = snapshot?.state.frame.size ?? .zero
        aspect = size.width > 0 && size.height > 0 ? Double(size.width / size.height) : 1.5
        let artwork = snapshot.flatMap { Self.application($0.pid) }.flatMap { Self.artworks[$0] }
        icon = artwork?.icon
        tint = artwork?.tint ?? NSColor.gray.cgColor
        skeleton = artwork?.skeleton ?? .document
    }

    private static func application(_ pid: Int32) -> URL? {
        NSRunningApplication(processIdentifier: pid)?.bundleURL
    }

    /// Decoding icons takes tens of milliseconds, so it happens off the main actor, once per app.
    static func prepare(_ pids: Set<Int32>) async {
        let missing = Set(pids.compactMap(application)).subtracting(artworks.keys)
        guard !missing.isEmpty, let page = URL(string: "https://example.com") else { return }
        let browsers = Set(NSWorkspace.shared.urlsForApplications(toOpen: page))
        await withTaskGroup(of: (URL, AppArtwork).self) { group in
            for url in missing {
                let opensWebPages = browsers.contains(url)
                group.addTask { (url, AppArtwork(application: url, opensWebPages: opensWebPages)) }
            }
            for await (url, artwork) in group { artworks[url] = artwork }
        }
    }
}

/// A window outline with the app's icon and name in the middle. It is laid out
/// for its exact size on every frame, so nothing is stretched or blurred.
@MainActor final class CarouselSkeletonLayer {
    let layer = CAGradientLayer()
    private static let markSize = CGSize(width: 560, height: 290)
    private static let largestMark: CGFloat = 1.4
    private let kind: CarouselSkeleton
    private let blocks: [CALayer]
    private let lights: [CALayer]
    private let glow = CAGradientLayer()
    private let mark = CALayer()

    init(face: CarouselFace, dark: Bool, scale: CGFloat) {
        kind = face.skeleton
        let base = NSColor(deviceWhite: dark ? 0.17 : 0.97, alpha: 1)
        let ink = NSColor(deviceWhite: dark ? 1 : 0, alpha: 1)
        let tint = NSColor(cgColor: face.tint)?.usingColorSpace(.deviceRGB) ?? base
        func mixed(_ amount: CGFloat) -> CGColor {
            (base.blended(withFraction: amount, of: tint) ?? base).cgColor
        }
        layer.colors = dark ? [mixed(0.1), mixed(0.03)] : [mixed(0.16), mixed(0.05)]
        layer.startPoint = CGPoint(x: 0.2, y: 0)
        layer.endPoint = CGPoint(x: 0.8, y: 1)
        layer.isGeometryFlipped = true
        blocks = kind.blocks(in: CGSize(width: 1200, height: 800)).map { block in
            let layer = CALayer()
            layer.backgroundColor =
                block.accent
                ? tint.withAlphaComponent(dark ? 0.6 : 0.45).cgColor
                : ink.withAlphaComponent(dark ? 0.085 : 0.06).cgColor
            layer.cornerCurve = .continuous
            return layer
        }
        lights = [NSColor.systemRed, .systemYellow, .systemGreen].map { color in
            let layer = CALayer()
            layer.backgroundColor = color.withAlphaComponent(0.85).cgColor
            return layer
        }
        for item in blocks + lights { layer.addSublayer(item) }
        // A soft light in the app's colour quiets the outline behind the icon and the name.
        glow.type = .radial
        let middle = NSColor(cgColor: mixed(dark ? 0.2 : 0.14)) ?? base
        glow.colors = [1, 0.94, 0.72, 0.3, 0.08, 0].map { middle.withAlphaComponent($0).cgColor }
        glow.locations = [0, 0.25, 0.5, 0.75, 0.9, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(glow)
        mark.bounds = CGRect(origin: .zero, size: Self.markSize)
        let icon = CALayer()
        icon.frame = CGRect(x: (Self.markSize.width - 176) / 2, y: 0, width: 176, height: 176)
        icon.contents = face.icon
        icon.contentsGravity = .resizeAspect
        icon.minificationFilter = .trilinear
        // The parent is flipped; the picture is not.
        icon.isGeometryFlipped = true
        mark.addSublayer(icon)
        for (text, size, weight, y, strength) in [
            (face.name, 36.0, NSFont.Weight.semibold, 192.0, 0.92),
            (face.title == face.name ? "" : face.title, 18, .regular, 244, 0.55),
        ] {
            let label = CATextLayer()
            label.string = text
            label.font = NSFont.systemFont(ofSize: size, weight: weight)
            label.fontSize = size
            label.foregroundColor = ink.withAlphaComponent(strength).cgColor
            label.alignmentMode = .center
            label.truncationMode = .end
            label.contentsScale = scale * Self.largestMark
            label.frame = CGRect(x: 0, y: y, width: Self.markSize.width, height: size * 1.3)
            mark.addSublayer(label)
        }
        layer.addSublayer(mark)
    }

    func place(_ bounds: CGRect) {
        layer.frame = bounds
        for (layer, block) in zip(blocks, kind.blocks(in: bounds.size)) {
            layer.frame = block.frame
            layer.cornerRadius = min(block.radius, min(block.frame.width, block.frame.height) / 2)
        }
        let unit = min(1, max(0.5, min(bounds.width / 1200, bounds.height / 800)))
        for (index, light) in lights.enumerated() {
            light.frame = CGRect(
                x: (16 + CGFloat(index) * 21) * unit, y: 14 * unit, width: 13 * unit, height: 13 * unit)
            light.cornerRadius = 6.5 * unit
        }
        let scale = min(
            Self.largestMark, bounds.width * 0.9 / Self.markSize.width, bounds.height * 0.42 / Self.markSize.height)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        mark.position = center
        mark.transform = CATransform3DMakeScale(scale, scale, 1)
        glow.frame = CGRect(
            x: center.x - 520 * scale, y: center.y - 360 * scale, width: 1040 * scale, height: 720 * scale)
    }
}
