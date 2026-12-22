import AppKit
import Observation
import SpaceTabsCore
import SwiftUI

struct CarouselStripItem: Identifiable {
    let id: UUID
    let name: String
    let title: String
    let icon: CGImage?
    var image: CGImage?
}

/// The windows of one display.
struct CarouselStripGroup: Identifiable {
    let id: Int
    let name: String
    let portrait: Bool
    let items: [CarouselStripItem]
}

@MainActor @Observable final class CarouselStripModel {
    var groups: [CarouselStripGroup] = []
    var current: UUID?
    var hint = ""
}

/// Thumbnails of every window in the carousel. It appears with each change and
/// fades out by itself unless the pointer is over it.
@MainActor final class CarouselStrip {
    let model = CarouselStripModel()
    private let panel: NSPanel
    private var hideTask: Task<Void, Never>?
    private var hovered = false

    init(frame: CGRect, choose: @escaping (UUID) -> Void) {
        panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
        panel.alphaValue = 0
        panel.contentView = TabBarHostingView(
            rootView: CarouselStripView(model: model, choose: choose) { [weak self] hovering in
                self?.hovered = hovering
                if !hovering { self?.scheduleHide() }
            })
    }

    func show() {
        panel.ignoresMouseEvents = false
        panel.orderFrontRegardless()
        fade(to: 1, duration: 0.18)
        scheduleHide()
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(2200)) } catch { return }
            guard let self, !hovered else { return }
            hide()
        }
    }

    private func hide() {
        // Clicks go through while it fades out.
        panel.ignoresMouseEvents = true
        fade(to: 0, duration: 0.3)
    }

    func close() {
        hideTask?.cancel()
        panel.close()
    }

    private func fade(to alpha: CGFloat, duration: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = alpha
        }
    }
}

private struct CarouselStripView: View {
    private let localization = AppLocalization.shared
    let model: CarouselStripModel
    let choose: (UUID) -> Void
    let hover: (Bool) -> Void

    var body: some View {
        let _ = localization.language
        VStack(spacing: 5) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(model.groups) { group in
                            CarouselStripGroupView(
                                group: group, current: model.current, labelled: model.groups.count > 1, choose: choose)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(.center)
                .onChange(of: model.current, initial: true) {
                    withAnimation(.snappy(duration: 0.3)) { proxy.scrollTo(model.current, anchor: .center) }
                }
            }
            Text(model.hint).font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.top, 10).padding(.bottom, 7)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.14))
        )
        .environment(\.colorScheme, .dark)
        .onHover(perform: hover)
        .padding(6)
    }
}

/// A tinted background and the display name tell which monitor the windows live on.
private struct CarouselStripGroupView: View {
    let group: CarouselStripGroup
    let current: UUID?
    let labelled: Bool
    let choose: (UUID) -> Void
    private var active: Bool { group.items.contains { $0.id == current } }

    var body: some View {
        VStack(spacing: 4) {
            if labelled {
                Label(group.name, systemImage: group.portrait ? "rectangle.portrait" : "display")
                    .font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
                    .foregroundStyle(active ? .primary : .secondary)
                    .frame(maxWidth: CGFloat(group.items.count) * 122 - 10)
            }
            HStack(spacing: 10) {
                ForEach(group.items) { item in
                    Button {
                        choose(item.id)
                    } label: {
                        CarouselThumbnail(item: item, active: item.id == current)
                    }
                    .buttonStyle(.plain)
                    .id(item.id)
                }
            }
        }
        .padding(.horizontal, labelled ? 6 : 0).padding(.vertical, labelled ? 5 : 0)
        .background(
            .white.opacity(labelled ? (active ? 0.15 : 0.06) : 0),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .animation(.snappy(duration: 0.25), value: active)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(group.name)
    }
}

private struct CarouselThumbnail: View {
    let item: CarouselStripItem
    let active: Bool

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                if let image = item.image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                        .frame(width: 104, height: 66, alignment: .top)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.1))
                    if let icon = item.icon {
                        Image(decorative: icon, scale: 1).resizable().interpolation(.high).frame(width: 40, height: 40)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .frame(width: 104, height: 66)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(active ? Color.accentColor : .white.opacity(0.18), lineWidth: active ? 3 : 1)
            )
            .overlay(alignment: .bottomTrailing) {
                if item.image != nil, let icon = item.icon {
                    Image(decorative: icon, scale: 1).resizable().interpolation(.high).frame(width: 22, height: 22)
                        .offset(x: 5, y: 5)
                }
            }
            .scaleEffect(active ? 1 : 0.9)
            .opacity(active ? 1 : 0.72)
            Text(item.name).font(.system(size: 11, weight: active ? .semibold : .regular)).lineLimit(1)
                .foregroundStyle(active ? .primary : .secondary)
            Text(item.title).font(.system(size: 9.5)).lineLimit(1).foregroundStyle(.secondary)
        }
        .frame(width: 112)
        .animation(.snappy(duration: 0.25), value: active)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.name), \(item.title)")
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }
}
