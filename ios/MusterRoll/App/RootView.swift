import SwiftUI
import SwiftData

/// Two-tab shell: Armies / Paint Rack. Mirrors the web `.tabs` in `index.html` and the
/// theme application from `js/ui/theme.js`.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Query private var armies: [Army]
    @Query private var paints: [Paint]
    @Query private var configs: [AppConfiguration]

    @SceneStorage("selectedTab") private var selectedTab = AppTab.armies

    enum AppTab: String { case armies, paints }

    private var theme: ThemePreference { configs.first?.theme ?? .system }

    private var unitCount: Int { armies.reduce(0) { $0 + $1.units.count } }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(value: AppTab.armies) {
                NavigationStack { ArmiesScreen() }
            } label: {
                Label("Armies", systemImage: "shield.lefthalf.filled")
            }
            .badge(unitCount)

            Tab(value: AppTab.paints) {
                NavigationStack { PaintRackScreen() }
            } label: {
                Label("Paint Rack", systemImage: "paintpalette")
            }
            .badge(paints.count)
        }
        .tint(Color(hex: "#c9a44c"))
        .preferredColorScheme(theme.colorScheme)
    }
}

#Preview {
    RootView()
        .modelContainer(AppContainer.previewContainer())
}
