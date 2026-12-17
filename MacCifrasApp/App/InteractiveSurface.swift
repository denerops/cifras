import AppKit
import SwiftUI

enum InteractiveSurface: Equatable {
    case row
    case card
    case pill
    case icon
}

/// Hover wash, press scale, and a pointing cursor for tappable library surfaces.
struct InteractiveSurfaceStyle: ButtonStyle {
    var kind: InteractiveSurface = .row
    var cornerRadius: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View {
        InteractiveSurfaceBody(configuration: configuration, kind: kind, cornerRadius: cornerRadius)
    }
}

extension ButtonStyle where Self == InteractiveSurfaceStyle {
    static var interactiveRow: InteractiveSurfaceStyle { InteractiveSurfaceStyle(kind: .row) }
    static var interactivePill: InteractiveSurfaceStyle { InteractiveSurfaceStyle(kind: .pill) }
    static var interactiveIcon: InteractiveSurfaceStyle { InteractiveSurfaceStyle(kind: .icon) }

    static func interactiveCard(cornerRadius: CGFloat = 12) -> InteractiveSurfaceStyle {
        InteractiveSurfaceStyle(kind: .card, cornerRadius: cornerRadius)
    }
}

private struct InteractiveSurfaceBody: View {
    let configuration: ButtonStyleConfiguration
    var kind: InteractiveSurface
    var cornerRadius: CGFloat
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .overlay {
                highlight
                    .fill(Color.white.opacity(wash))
                    .allowsHitTesting(false)
            }
            .scaleEffect(scale)
            .animation(.snappy(duration: 0.16), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovering)
            .onHover { hovering in
                isHovering = hovering
                if hovering {
                    NSCursor.pointingHand.set()
                } else {
                    NSCursor.arrow.set()
                }
            }
    }

    private var wash: Double {
        if configuration.isPressed { return kind == .icon ? 0.16 : 0.10 }
        if isHovering { return kind == .icon ? 0.10 : 0.06 }
        return 0
    }

    private var scale: CGFloat {
        if configuration.isPressed {
            return kind == .icon ? 0.92 : 0.985
        }
        if isHovering, kind == .card {
            return 1.015
        }
        return 1
    }

    private var highlight: AnyShape {
        switch kind {
        case .row, .card:
            AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        case .pill:
            AnyShape(Capsule(style: .continuous))
        case .icon:
            AnyShape(Circle())
        }
    }
}
