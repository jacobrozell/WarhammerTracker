import SwiftUI
import SwiftData

/// Armies tab (M2): stats header, collection meter, and editable army cards with full unit
/// CRUD / advance / merge. Filters, search, sort (M3) and per-model squad UI (M4) are
/// specced separately. See `docs/ios-spec/03-armies.md`.
struct ArmiesScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Army.sortIndex) private var armies: [Army]
    @Query private var configs: [AppConfiguration]

    @State private var showAddArmy = false

    private var overrides: [FactionPresetOverride] { configs.first?.factionOverrides ?? [] }
    private var globalPipeline: [PipelineStage]? { configs.first?.globalPipeline }
    private var resolvedGlobal: [PipelineStage] { Pipeline.resolve(globalPipeline) }
    private var armyNames: [String] { armies.map(\.name) }

    var body: some View {
        Group {
            if armies.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ArmyStatsHeader(armies: armies, pipeline: resolvedGlobal)
                        ForEach(armies) { army in
                            ArmyCard(army: army, overrides: overrides,
                                     globalPipeline: globalPipeline, allArmyNames: armyNames)
                        }
                    }
                    .padding()
                }
            }
        }
        .navigationTitle("Armies")
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button("New army", systemImage: "plus") { showAddArmy = true }
                if !armies.isEmpty {
                    Menu("View", systemImage: "rectangle.expand.vertical") {
                        Button("Expand all") { ArmyStore.setCollapseAll(false, in: context) }
                        Button("Collapse all") { ArmyStore.setCollapseAll(true, in: context) }
                    }
                }
            }
        }
        .dataPortToolbar(.armies)
        .sheet(isPresented: $showAddArmy) {
            AddArmySheet { game, faction, name in
                ArmyStore.addArmy(name: name, game: game, faction: faction, in: context)
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No armies yet", systemImage: "shield")
        } description: {
            Text("Import warhammer_armies.csv via the Data menu, add a new army, or load the sample collection. Then switch to the Paint Rack tab for paints.")
        } actions: {
            Button("Load sample data") { _ = DataActions.loadSample(ctx: context) }
                .buttonStyle(.borderedProminent)
            Button("New army") { showAddArmy = true }
        }
    }
}

#Preview("Empty") {
    NavigationStack { ArmiesScreen() }
        .modelContainer(AppContainer.previewContainer())
}
