import SwiftUI
import SwiftData

/// Armies tab. M1 scaffold: empty state + a minimal read-only army list that demonstrates
/// the domain layer (crest resolution + model-weighted progress). Full inline editing,
/// filters, stats, and meters are specced in `docs/ios-spec/03-armies.md` and `06`.
struct ArmiesScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Army.sortIndex) private var armies: [Army]
    @Query private var configs: [AppConfiguration]

    private var overrides: [FactionPresetOverride] { configs.first?.factionOverrides ?? [] }
    private var globalPipeline: [PipelineStage]? { configs.first?.globalPipeline }

    var body: some View {
        Group {
            if armies.isEmpty {
                emptyState
            } else {
                List(armies) { army in
                    ArmyRowSummary(army: army,
                                   overrides: overrides,
                                   pipeline: Pipeline.forArmy(army, global: globalPipeline))
                }
            }
        }
        .navigationTitle("Armies")
        .dataPortToolbar(.armies)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No armies yet", systemImage: "shield")
        } description: {
            Text("Import warhammer_armies.csv via the Data menu, or load the sample collection. Then switch to the Paint Rack tab for paints.")
        } actions: {
            Button("Load sample data") {
                _ = DataActions.loadSample(ctx: context)
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

/// Minimal army summary row: resolved crest, name, meta, percent complete.
private struct ArmyRowSummary: View {
    let army: Army
    let overrides: [FactionPresetOverride]
    let pipeline: [PipelineStage]

    var body: some View {
        let p = army.presentation(overrides: overrides)
        let pct = Int((Pipeline.progress(of: army.units, pipeline) * 100).rounded())

        HStack(spacing: 12) {
            Text(p.crest)
                .font(.system(.caption, design: .serif).weight(.bold))
                .padding(6)
                .frame(minWidth: 40)
                .background(Color(hex: p.colorHex), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.black)
            VStack(alignment: .leading, spacing: 2) {
                Text(army.name).font(.headline)
                Text("\(army.game) · \(army.faction) · \(army.units.count) entries")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(pct)%").font(.system(.body, design: .serif)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(army.name), \(army.faction), \(pct) percent complete")
    }
}

#Preview {
    NavigationStack { ArmiesScreen() }
        .modelContainer(AppContainer.previewContainer())
}
