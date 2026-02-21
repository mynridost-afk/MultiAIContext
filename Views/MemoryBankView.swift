import SwiftUI
import SwiftData
struct MemoryBankView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    
    // This fetches EVERYTHING
    @Query(sort: \MemoryItem.timestamp, order: .reverse) private var allMemories: [MemoryItem]
    
    let currentProject: String
    
    // Filtered list based on the project passed in
    var filteredMemories: [MemoryItem] {
        allMemories.filter { $0.project == currentProject }
    }
    
    var body: some View {
        NavigationStack {
            List {
                if filteredMemories.isEmpty {
                    Text("No history for this project yet.")
                        .foregroundColor(.gray)
                } else {
                    ForEach(filteredMemories) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.rawText)
                                .font(.body)
                            Text("\(item.aiModel.uppercased()) • \(item.timestamp.formatted(date: .omitted, time: .shortened))")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .onDelete(perform: delete)
                }
            }
            .navigationTitle("\(currentProject) History")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
    
    private func delete(at offsets: IndexSet) {
        for index in offsets {
            let itemToDelete = filteredMemories[index]
            context.delete(itemToDelete)
        }
        try? context.save()
    }
}
