import SwiftUI

/// Three book spines side-by-side with slightly varying heights,
/// colored red / teal / gold, with "ShelfAware" in a serif font below.
struct LogoView: View {

    fileprivate struct Spine {
        let width:  CGFloat
        let height: CGFloat
        let color:  Color
    }

    private let spines: [Spine] = [
        Spine(width: 28, height: 56, color: .shelfSpine1),
        Spine(width: 22, height: 48, color: .shelfSpine2),
        Spine(width: 32, height: 60, color: .shelfSpine3)
    ]

    var body: some View {
        VStack(spacing: 6) {
            // Spine group – align bottoms
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(spines.indices, id: \.self) { i in
                    SpineView(spine: spines[i])
                }
            }

            Text("ShelfAware")
                .font(.custom("Georgia", size: 20))
                .fontWeight(.semibold)
                .foregroundColor(.shelfBrown)
        }
    }
}

private struct SpineView: View {
    let spine: LogoView.Spine

    var body: some View {
        spine.color
            .frame(width: spine.width, height: spine.height)
            .clipShape(RoundedCorner(radius: 4, corners: [.topLeft, .topRight]))
            .overlay(
                // Page-edge lines at 1/3 and 2/3 of the width
                HStack(spacing: 0) {
                    Spacer()
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 1)
                    Spacer()
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 1)
                    Spacer()
                }
            )
    }
}

// MARK: - RoundedCorner helper

private struct RoundedCorner: Shape {
    var radius: CGFloat
    var corners: UIRectCorner

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect:    rect,
            byRoundingCorners: corners,
            cornerRadii:    CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

// MARK: - Preview

#Preview {
    LogoView()
        .padding()
        .background(Color.shelfCream)
}
