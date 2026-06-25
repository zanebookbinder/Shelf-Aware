import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("colorScheme") private var colorSchemePreference: String = "system"

    private let privacyURL = URL(string: "https://www.termsfeed.com/live/1d206fe3-12b1-48ad-8e19-780353d715e2")
    private let githubURL  = URL(string: "https://github.com/zanebookbinder/Shelf-Aware")

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Logo + name
                    VStack(spacing: 12) {
                        LogoView()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)

                    // Description
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Photograph a bookshelf and instantly see what's on it.")
                            .font(.headline)
                            .foregroundColor(.shelfBrown)

                        Text("Point ShelfAware at a shelf — at a bookstore, a library, or a friend's place — and it identifies the books for you. For each one you get its rating, a description, genres, and cover art, and you can pinpoint exactly where it sits on the shelf.")
                            .foregroundColor(.primary)

                        Text("What it can do")
                            .font(.headline)
                            .foregroundColor(.shelfBrown)
                            .padding(.top, 4)

                        VStack(alignment: .leading, spacing: 8) {
                            featureRow("camera.viewfinder", "Identify books from a photo of their spines or covers")
                            featureRow("trophy.fill", "Rank the best-rated books on any shelf")
                            featureRow("mappin.and.ellipse", "Locate a book's exact spot on the shelf")
                            featureRow("bookmark.fill", "Bookmark books and revisit your scan history")
                            featureRow("star.fill", "See ratings, summaries, and genres for each book")
                        }
                    }

                    // AI disclaimer
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.shelfGold)
                        Text("Book identification and details are generated using AI, so ShelfAware can occasionally misread a spine or show inaccurate information. Please double-check anything important before relying on it.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.shelfGold.opacity(0.12))
                    )

                    // Links
                    VStack(spacing: 0) {
                        if let privacyURL {
                            linkRow("hand.raised.fill", "Privacy Policy", url: privacyURL)
                            Divider()
                        }
                        if let githubURL {
                            linkRow("chevron.left.forwardslash.chevron.right", "Source Code on GitHub", url: githubURL)
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.shelfCard)
                    )

                    // Appearance
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Appearance")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 4)
                        Picker("Appearance", selection: $colorSchemePreference) {
                            Text("System").tag("system")
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                        }
                        .pickerStyle(.segmented)
                    }

                    Text("Version \(appVersion)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
                .padding()
            }
            .background(Color.shelfCream.ignoresSafeArea())
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onChange(of: colorSchemePreference) { _, new in applyColorScheme(new) }
    }

    private func featureRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(.shelfTeal)
                .frame(width: 22)
            Text(text)
                .foregroundColor(.primary)
            Spacer(minLength: 0)
        }
    }

    private func linkRow(_ icon: String, _ title: String, url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(.shelfTeal)
                    .frame(width: 22)
                Text(title)
                    .foregroundColor(.shelfBrown)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding()
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}

#Preview {
    AboutView()
}
