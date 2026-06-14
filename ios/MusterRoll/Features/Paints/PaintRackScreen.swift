import SwiftUI
import SwiftData

/// Paint Rack tab. M1 scaffold: empty state + a minimal read-only grid. Full CRUD, filters,
/// source linking, and stats are specced in `docs/ios-spec/05-paints.md`.
struct PaintRackScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Paint.name) private var paints: [Paint]

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 12)]

    var body: some View {
        Group {
            if paints.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(paints) { paint in
                            PaintCardSummary(paint: paint)
                        }
                    }
                    .padding()
                }
            }
        }
        .navigationTitle("Paint Rack")
        .dataPortToolbar(.paints)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No paints yet", systemImage: "paintpalette")
        } description: {
            Text("Import warhammer_paint_inventory.csv via the Data menu, or load the sample collection.")
        } actions: {
            Button("Load sample data") {
                _ = DataActions.loadSample(ctx: context)
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

private struct PaintCardSummary: View {
    let paint: Paint

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(hex: paint.swatchHex))
                .frame(height: 36)
            HStack {
                Text(paint.name).font(.subheadline.bold())
                if paint.low {
                    Text("LOW").font(.caption2.bold())
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(.orange.opacity(0.25), in: Capsule())
                }
            }
            let meta = [paint.type, paint.brand].filter { !$0.isEmpty }.joined(separator: " · ")
            if !meta.isEmpty {
                Text(meta).font(.caption).foregroundStyle(.secondary)
            }
            if paint.qty > 1 {
                Text("×\(paint.qty)").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    NavigationStack { PaintRackScreen() }
        .modelContainer(AppContainer.previewContainer())
}
