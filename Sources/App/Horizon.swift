import SwiftUI

// A fixed skyline makes each state recognizable even before reading the status.
struct Horizon: View {
    let active: Bool
    let paused: Bool

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let sky: [Color] = active
                ? [Color(red: 0.20, green: 0.16, blue: 0.40), Color(red: 0.79, green: 0.37, blue: 0.46),
                   Color(red: 1, green: 0.71, blue: 0.36)]
                : [Color(red: 0.055, green: 0.10, blue: 0.23), Color(red: 0.15, green: 0.29, blue: 0.50),
                   Color(red: 0.41, green: 0.57, blue: 0.69)]
            let bounds = Path(CGRect(origin: .zero, size: size))
            context.fill(bounds, with: .linearGradient(Gradient(colors: sky), startPoint: .zero,
                                                        endPoint: CGPoint(x: w * 0.37, y: h)))
            let center = CGPoint(x: w - 65, y: h * 0.50)
            for i in 0..<17 {
                let p = CGPoint(x: w - CGFloat((i * 79) % 150) - 6, y: CGFloat((i * 29) % 53) + 6)
                let r: CGFloat = i % 4 == 0 ? 1.8 : 1
                context.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: r, height: r)),
                             with: .color(.white.opacity(0.75)))
            }
            let light = active ? Color(red: 1, green: 0.92, blue: 0.65) : Color.white
            for r: CGFloat in [42, 32, 23] {
                var disk = Path(ellipseIn: CGRect(x: center.x-r, y: center.y-r, width: 2*r, height: 2*r))
                if !active && !paused && r == 23 {
                    disk.addEllipse(in: CGRect(x: center.x-9, y: center.y-30, width: 40, height: 40))
                    context.drawLayer { layer in
                        layer.clip(to: Path(ellipseIn: CGRect(x: center.x-r, y: center.y-r, width: 2*r, height: 2*r)))
                        layer.fill(disk, with: .color(light), style: FillStyle(eoFill: true))
                    }
                } else {
                    context.fill(disk, with: .color(light.opacity(r == 23 ? 1 : 0.13)))
                }
            }
            if paused {
                for dx: CGFloat in [-7, 2] {
                    context.fill(Path(roundedRect: CGRect(x: center.x+dx, y: center.y-9, width: 5, height: 18),
                                      cornerRadius: 2), with: .color(.indigo))
                }
            }
            let ridges: [[CGFloat]] = [[0.79,0.75,0.78,0.70,0.74,0.68,0.48,0.59,0.71,0.65,0.44],
                                        [0.89,0.75,0.79,0.85,0.81,0.67,0.60,0.78,0.75,0.58,0.54],
                                        [0.88,0.84,0.88,0.82,0.77,0.81,0.86,0.83,0.72,0.69,0.59]]
            for (index, heights) in ridges.enumerated() {
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: h))
                for (i, height) in heights.enumerated() {
                    ridge.addLine(to: CGPoint(x: CGFloat(i) * w / 10, y: height * h))
                }
                ridge.addLine(to: CGPoint(x: w, y: h))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(Color(red: 0.08, green: 0.10, blue: 0.24)
                    .opacity([0.34,0.54,0.93][index])))
            }
            context.fill(bounds, with: .linearGradient(Gradient(colors: [
                Color(red: 0.08, green: 0.10, blue: 0.24).opacity(0.90), .clear
            ]), startPoint: .zero, endPoint: CGPoint(x: w * 0.79, y: 0)))
        }
        .accessibilityHidden(true)
    }
}
