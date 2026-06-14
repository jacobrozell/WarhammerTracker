import SwiftUI

/// Collection stats tiles + overall progress meter. Mirrors `renderArmyStats`.
/// M2 shows unfiltered totals; the `(filtered)` scoping arrives with filters in M3.
struct ArmyStatsHeader: View {
    let armies: [Army]
    let pipeline: [PipelineStage]

    private var units: [Unit] { armies.flatMap(\.units) }

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 8)]

    var body: some View {
        let u = units
        let models = u.reduce(0) { $0 + $1.modelCount }
        let based = u.filter { $0.state == "Based" }.count
        let done = u.filter { $0.state == "Done" }.count
        let first = pipeline.first?.key
        let wip = u.filter { !Pipeline.doneStates.contains($0.state) && $0.state != first }.count
        let todo = u.filter { $0.state == first }.count
        let overall = Int((Pipeline.progress(of: u, pipeline) * 100).rounded())

        VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 8) {
                StatTile(value: u.count, label: "Unit Entries")
                StatTile(value: models, label: "Models (est.)", accent: true)
                StatTile(value: based, label: "Based")
                StatTile(value: done, label: "Done")
                StatTile(value: wip, label: "In Progress")
                StatTile(value: todo, label: "On the Sprue")
                StatTile(value: armies.count, label: "Armies")
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Collection Progress (by model count)")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(overall)%").font(.caption.weight(.semibold))
                }
                ProgressMeter(segments: Pipeline.segments(of: u, pipeline))
                ProgressLegend(segments: Pipeline.segments(of: u, pipeline))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Collection progress \(overall) percent")
        }
    }
}

/// Wrapping legend of swatch + stage name under the collection meter.
struct ProgressLegend: View {
    let segments: [ProgressSegment]

    var body: some View {
        if !segments.isEmpty {
            FlowText(segments: segments)
        }
    }
}

/// Simple wrapping row of legend chips.
private struct FlowText: View {
    let segments: [ProgressSegment]
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
    }
    private var row: some View {
        HStack(spacing: 10) {
            ForEach(segments) { seg in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(Color(hex: seg.hex)).frame(width: 8, height: 8)
                    Text(seg.key).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
}
