import SwiftUI
import PhotosUI
import SwiftData

struct ScanView: View {
    @StateObject private var viewModel = ScanViewModel()
    @Environment(\.modelContext) private var modelContext

    @State private var showCamera   = false
    @State private var photosItem: PhotosPickerItem?
    @State private var navigateToResults: Shelf?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.shelfCream.ignoresSafeArea()

                switch viewModel.state {
                case .idle, .imageSelected:
                    idleContent
                case .analyzing, .enriching:
                    AnalyzingView(state: viewModel.state)
                        .transition(.opacity)
                case .complete(let shelf):
                    Color.shelfCream.ignoresSafeArea()
                        .onAppear { navigateToResults = shelf }
                case .failed(let error):
                    errorContent(error)
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    LogoView()
                }
            }
            .navigationDestination(item: $navigateToResults) { shelf in
                ResultsView(shelf: shelf)
                    .onAppear { viewModel.reset() }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraView { image in
                    showCamera = false
                    Task {
                        await viewModel.analyze(image: image, modelContext: modelContext)
                    }
                } onDismiss: {
                    showCamera = false
                }
                .ignoresSafeArea()
            }
            .onChange(of: photosItem) { _, item in
                Task {
                    guard let item else { return }
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await viewModel.analyze(image: image, modelContext: modelContext)
                    }
                    photosItem = nil
                }
            }
        }
    }

    // MARK: - Idle Content

    private var idleContent: some View {
        VStack(spacing: 24) {
            Text("Photograph your bookshelf and\ndiscover what's on it.")
                .font(.custom("Georgia", size: 16))
                .foregroundColor(.shelfBrown.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            // Take Photo card
            Button {
                showCamera = true
            } label: {
                ScanOptionCard(
                    icon:    "camera.fill",
                    title:   "Take Photo",
                    subtitle: "Use your camera"
                )
            }
            .buttonStyle(.plain)

            // Choose from Library card
            PhotosPicker(selection: $photosItem, matching: .images) {
                ScanOptionCard(
                    icon:    "photo.on.rectangle",
                    title:   "Choose from Library",
                    subtitle: "Select an existing photo"
                )
            }
            .buttonStyle(.plain)
        }
        .padding()
    }

    // MARK: - Error Content

    private func errorContent(_ error: AppError) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(.shelfGold)

            Text("Oops!")
                .font(.custom("Georgia", size: 24))
                .foregroundColor(.shelfBrown)

            Text(error.localizedDescription)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            if let suggestion = error.recoverySuggestion {
                Text(suggestion)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button("Try Again") {
                viewModel.reset()
            }
            .buttonStyle(.borderedProminent)
            .tint(.shelfTeal)
        }
        .padding()
    }
}

// MARK: - ScanOptionCard

private struct ScanOptionCard: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundColor(.shelfTeal)
                .frame(width: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.shelfBrown)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundColor(.shelfBrown.opacity(0.4))
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.white)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 2)
        )
    }
}

#Preview {
    ScanView()
        .modelContainer(for: [Shelf.self, Book.self], inMemory: true)
}
