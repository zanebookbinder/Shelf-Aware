import SwiftUI
import SwiftData

struct HistoryView: View {
    @Query(sort: \Shelf.capturedAt, order: .reverse) private var shelves: [Shelf]
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            ZStack {
                Color.shelfCream.ignoresSafeArea()

                if shelves.isEmpty {
                    emptyState
                } else {
                    shelfList
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    // Hidden; title is shown via navigationTitle
                    EmptyView()
                }
            }
        }
    }

    // MARK: - Sub-views

    private var shelfList: some View {
        List {
            ForEach(shelves) { shelf in
                NavigationLink {
                    ResultsView(shelf: shelf)
                } label: {
                    HistoryRowView(shelf: shelf)
                }
                .listRowBackground(Color.shelfCard)
            }
            .onDelete(perform: deleteShelves)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 52))
                .foregroundColor(.shelfBrown.opacity(0.25))

            Text("No Scans Yet")
                .font(.custom("Georgia", size: 22))
                .foregroundColor(.shelfBrown)

            Text("Scan a bookshelf to see your history here.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    // MARK: - Actions

    private func deleteShelves(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(shelves[index])
        }
        try? modelContext.save()
    }
}

#Preview {
    HistoryView()
        .modelContainer(for: [Shelf.self, Book.self], inMemory: true)
}
