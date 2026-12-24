import RoyalVNCKit
import SwiftUI

struct PortraitTrackpad: View {
    let session: VNCSession

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Canvas { context, size in
                    var dots = Path()
                    for x in stride(from: 14.0, to: size.width, by: 18) {
                        for y in stride(from: 14.0, to: size.height, by: 18) {
                            dots.addEllipse(in: CGRect(x: x, y: y, width: 1.8, height: 1.8))
                        }
                    }
                    context.fill(dots, with: .color(.white.opacity(0.10)))
                }
                VStack(spacing: 9) {
                    Image(systemName: "rectangle.and.hand.point.up.left").font(.title2)
                    Text("Gładzik").font(.subheadline.weight(.medium))
                }
                .foregroundStyle(AppTheme.muted)
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                .accessibilityHidden(true)
                TrackpadSurface(session: session)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Gładzik")
                    .accessibilityIdentifier("portrait-trackpad")
            }
            Divider()
            HStack(spacing: 0) {
                click("Lewy przycisk", .left)
                Divider()
                click("Prawy przycisk", .right)
            }
            .frame(height: 56)
        }
        .background(Color(rgb: 0x141A23))
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 25, style: .continuous).stroke(.white.opacity(0.12)).allowsHitTesting(false)
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func click(_ title: String, _ button: VNCMouseButton) -> some View {
        Button { session.click(button) } label: {
            Text(title).font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(button == .left ? "pad-left" : "pad-right")
    }
}

// Reuse the canvas's relative gesture recognizers, without a second framebuffer.
private struct TrackpadSurface: UIViewRepresentable {
    let session: VNCSession
    func makeUIView(context: Context) -> RemoteCanvasUIView {
        let surface = RemoteCanvasUIView()
        surface.trackpadOnly = true
        surface.backgroundColor = .clear
        surface.session = session
        return surface
    }
    func updateUIView(_ surface: RemoteCanvasUIView, context: Context) {
        surface.update(image: nil, framebufferSize: session.framebufferSize, cursorPoint: session.cursorPoint)
    }
}
