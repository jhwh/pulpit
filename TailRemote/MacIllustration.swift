import SwiftUI

/// A static illustration, never a cached screenshot of the user's desktop.
struct MacIllustration: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 480, size.height / 282)
            context.translateBy(x: (size.width - 480 * scale) / 2, y: (size.height - 282 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let screen = CGRect(x: 37, y: 9, width: 406, height: 258)
            let rim = Path(roundedRect: screen, cornerRadius: 15)
            context.fill(rim, with: .linearGradient(Gradient(colors: [Color(rgb: 0x96ACBE), Color(rgb: 0x485867)]),
                                                   startPoint: .zero, endPoint: CGPoint(x: 36, y: 250)))
            context.fill(Path(roundedRect: screen.insetBy(dx: 2, dy: 2), cornerRadius: 13), with: .color(.black))
            let glass = CGRect(x: 45, y: 17, width: 390, height: 241)
            context.drawLayer { picture in
                picture.clip(to: Path(roundedRect: glass, cornerRadius: 8))
                picture.translateBy(x: glass.minX, y: glass.minY)
                Self.wallpaper(&picture)
            }
            context.fill(Path(roundedRect: CGRect(x: 218, y: 12, width: 44, height: 14), cornerRadius: 5),
                         with: .color(.black))
            context.fill(Path(ellipseIn: CGRect(x: 238.5, y: 19, width: 3, height: 3)),
                         with: .color(Color(rgb: 0x192334)))

            var base = Path()
            base.move(to: CGPoint(x: 3, y: 263))
            base.addLine(to: CGPoint(x: 477, y: 263))
            base.addQuadCurve(to: CGPoint(x: 454, y: 275), control: CGPoint(x: 477, y: 275))
            base.addLine(to: CGPoint(x: 26, y: 275))
            base.addQuadCurve(to: CGPoint(x: 3, y: 263), control: CGPoint(x: 3, y: 275))
            base.closeSubpath()
            context.fill(base, with: .linearGradient(Gradient(colors: [Color(rgb: 0xAFC3CD), Color(rgb: 0x84949E), Color(rgb: 0x344354)]),
                                                    startPoint: CGPoint(x: 0, y: 263), endPoint: CGPoint(x: 0, y: 275)))
            context.fill(Path(roundedRect: CGRect(x: 205, y: 263, width: 70, height: 4), cornerRadius: 2),
                         with: .color(.black.opacity(0.3)))
        }
        .aspectRatio(480 / 282, contentMode: .fit)
        .shadow(color: .black.opacity(0.36), radius: 22, y: 17)
        .accessibilityHidden(true)
    }

    static func wallpaper(_ ctx: inout GraphicsContext) {
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 241)
        let sun = CGPoint(x: 259, y: 111)
        ctx.fill(Path(bounds), with: .linearGradient(
            Gradient(colors: [0x122967, 0x4168AC, 0x9CCFDC, 0xFFD59D, 0xFA927E].map(Color.init(rgb:))),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: 154)))
        ctx.fill(Path(bounds), with: .radialGradient(Gradient(colors: [Color(rgb: 0xFFF0B7), .clear]),
                                                     center: sun, startRadius: 10, endRadius: 97))
        ctx.fill(Path(ellipseIn: CGRect(x: sun.x - 20, y: sun.y - 20, width: 40, height: 40)),
                 with: .color(Color(rgb: 0xFFFAE0)))
        for i in 0..<38 {
            let r = i % 4 == 0 ? 1.4 : 0.85
            let dot = CGRect(x: CGFloat(i * 67 % 391), y: CGFloat((i * 13 + i * i) % 69), width: r, height: r)
            ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.62)))
        }

        func ridge(_ coordinates: [(CGFloat, CGFloat)]) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: 241))
            for (x, y) in coordinates { path.addLine(to: CGPoint(x: x, y: y)) }
            path.addLine(to: CGPoint(x: 390, y: 241))
            path.closeSubpath()
            return path
        }
        let distant = ridge([(0,110),(39,114),(66,91),(85,112),(135,75),(145,87),(155,85),(196,121),
                             (215,111),(240,128),(259,133),(280,126),(298,105),(308,110),(351,83),(390,91)])
        ctx.fill(distant, with: .linearGradient(Gradient(colors: [Color(rgb: 0x5965A0),Color(rgb: 0xFCA687)]),
                                               startPoint: CGPoint(x: 53, y: 82), endPoint: CGPoint(x: 242, y: 145)))
        let mid = ridge([(0,84),(31,101),(65,118),(94,108),(109,115),(137,111),(175,134),(207,139),
                         (230,148),(275,143),(306,130),(329,127),(369,103),(390,110)])
        ctx.fill(mid, with: .color(Color(rgb: 0x3D597F)))
        ctx.fill(Path(CGRect(x: 0, y: 151, width: 390, height: 91)), with: .linearGradient(
            Gradient(colors: [Color(rgb: 0x9BC7CC),Color(rgb: 0x417F9B),Color(rgb: 0x163657)]),
            startPoint: CGPoint(x: 0, y: 151), endPoint: CGPoint(x: 0, y: 230)))
        for i in 0..<32 {
            let length = CGFloat(3 + (i * 31 % 30))
            let x = sun.x + CGFloat((i * 19) % 29 - 14) - length / 2
            let y = 152 + CGFloat(i) * 1.65
            ctx.fill(Path(CGRect(x: x, y: y, width: length, height: 0.95)),
                     with: .color(Color(rgb: 0xFFE9B3).opacity(0.86 - Double(i) / 44)))
        }
        let shore = ridge([(0,86),(46,122),(72,126),(104,145),(135,148),(150,157),(218,163),
                           (0,168),(0,241),(390,241),(390,175),(288,168),(265,166),(312,150),(342,133),(390,107)])
        ctx.fill(shore, with: .color(Color(rgb: 0x1B425B)))
        for i in 0..<78 {
            let x = CGFloat(i) * 5.2
            let y = 246 - max(0, 152 - x) * 0.6 - max(0, x - 275) * 0.61
            let height = CGFloat(7 + (i * 11) % 29)
            var pine = Path()
            for j in 0...2 {
                let b = y - CGFloat(j) * height * 0.2
                let w = height * (0.25 - CGFloat(j) * 0.045)
                pine.move(to: CGPoint(x: x-w, y: b))
                pine.addLine(to: CGPoint(x: x, y: b-height*0.56))
                pine.addLine(to: CGPoint(x: x+w, y: b))
                pine.closeSubpath()
            }
            ctx.fill(pine, with: .color(Color(rgb: 0x102740)))
        }
        let near = ridge([(0,145),(85,204),(156,225),(256,241),(331,206),(390,174)])
        ctx.fill(near, with: .color(Color(rgb: 0x102740)))
    }
}
