import SwiftUI

/// Claude's sunburst mark, drawn as radiating spindle rays in Claude's coral.
/// Rendered in code so it needs no bundled image asset.
struct ClaudeLogo: View {
    var size: CGFloat = 18
    var color: Color = Color(red: 0.851, green: 0.467, blue: 0.341) // Claude coral

    private let rayCount = 11

    var body: some View {
        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let outer = min(canvasSize.width, canvasSize.height) / 2
            let inner = outer * 0.10
            let halfWidth = outer * 0.17

            for i in 0..<rayCount {
                let angle = (Double(i) / Double(rayCount)) * 2 * .pi
                // A spindle (lens) ray pointing up from the center.
                var ray = Path()
                ray.move(to: CGPoint(x: 0, y: -inner))
                ray.addQuadCurve(to: CGPoint(x: 0, y: -outer),
                                 control: CGPoint(x: -halfWidth, y: -(inner + outer) / 2))
                ray.addQuadCurve(to: CGPoint(x: 0, y: -inner),
                                 control: CGPoint(x: halfWidth, y: -(inner + outer) / 2))

                let transform = CGAffineTransform(translationX: center.x, y: center.y)
                    .rotated(by: angle)
                context.fill(ray.applying(transform), with: .color(color))
            }
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    ClaudeLogo(size: 64)
        .padding()
        .background(Color(white: 0.95))
}
