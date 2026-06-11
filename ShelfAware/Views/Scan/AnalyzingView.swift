import SwiftUI

struct AnalyzingView: View {
    let state: ScanViewModel.ScanState

    @State private var bounceOffset: CGFloat = 0
    @State private var progressVisible = false

    private var message: String {
        switch state {
        case .analyzing:
            return "Reading your shelf…"
        case .enriching(let completed, let total):
            return "Found \(total) book\(total == 1 ? "" : "s") — looking them up… (\(completed)/\(total))"
        default:
            return "Working…"
        }
    }

    private var progress: Double {
        switch state {
        case .enriching(let completed, let total):
            guard total > 0 else { return 0 }
            return Double(completed) / Double(total)
        case .analyzing:
            return 0
        default:
            return 0
        }
    }

    private var showProgress: Bool {
        if case .enriching = state { return true }
        return false
    }

    var body: some View {
        ZStack {
            Color.shelfCream.ignoresSafeArea()

            VStack(spacing: 32) {
                // Bouncing logo
                LogoView()
                    .offset(y: bounceOffset)
                    .animation(
                        .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                        value: bounceOffset
                    )

                VStack(spacing: 16) {
                    Text(message)
                        .font(.custom("Georgia", size: 18))
                        .foregroundColor(.shelfBrown)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                        .animation(.easeInOut(duration: 0.3), value: message)

                    if showProgress {
                        ProgressView(value: progress)
                            .progressViewStyle(.linear)
                            .tint(.shelfTeal)
                            .frame(width: 240)
                            .transition(.opacity)
                    }
                }
            }
        }
        .onAppear {
            bounceOffset = -8
        }
    }
}

#Preview {
    AnalyzingView(state: .enriching(3, 12))
}
