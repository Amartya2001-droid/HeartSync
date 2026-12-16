import Foundation
import SwiftUI

struct JournalView: View {
    @EnvironmentObject private var store: HeartSyncStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedFilter: JournalFilter = .all
    @State private var searchText = ""
    @State private var deletionFailed = false
    @State private var pendingDeletion: [DailyCheckIn] = []
    @State private var confirmingDeletion = false
    @State private var sortOrder: JournalSortOrder = .newestFirst

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Use these moments to spot patterns: when connection rises, what helped? When it drops, what was missing?")
                            .foregroundStyle(.secondary)

                        Picker("Filter", selection: $selectedFilter) {
                            ForEach(JournalFilter.allCases) { filter in
                                Text(filter.title).tag(filter)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityLabel("Filter moments")
                        .accessibilityHint("Shows all moments, strong-connection days, or days needing care.")

                        HStack {
                            Text(resultSummary)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(HeartSyncTheme.ink)
                                .accessibilityLabel(resultSummary)
                            Spacer()
                            if !trimmedSearchText.isEmpty {
                                Button("Clear search") {
                                    searchText = ""
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(HeartSyncTheme.blush)
                            }
                        }

                        Picker("Sort", selection: $sortOrder) {
                            ForEach(JournalSortOrder.allCases) { sortOrder in
                                Text(sortOrder.title).tag(sortOrder)
                            }
                        }
                        .pickerStyle(.menu)
                        .accessibilityLabel("Sort moments")

                        if hasCustomViewState {
                            Button("Reset view") {
                                selectedFilter = .all
                                searchText = ""
                                sortOrder = .newestFirst
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(HeartSyncTheme.blush)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .accessibilityElement(children: .contain)
                } header: {
                    Text("Weekly story")
                }

                Section("Recap") {
                    if store.hasHistory {
                        recapCard(
                            title: "Strongest connection",
                            value: bestConnectionEntry?.note ?? "No standout moment yet.",
                            symbol: "heart.fill",
                            tint: HeartSyncTheme.blush
                        )
                        recapCard(
                            title: "Needs extra care",
                            value: lowestConnectionEntry?.note ?? "No lower-connection moment yet.",
                            symbol: "bolt.horizontal.circle",
                            tint: HeartSyncTheme.coral
                        )
                    } else {
                        Text("Once a few check-ins are logged, this recap will surface the strongest and most repair-worthy moments.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Week at a glance") {
                    summaryLayout {
                        summaryPill(
                            title: "Entries",
                            value: "\(filteredHistory.count)",
                            tint: HeartSyncTheme.blush
                        )
                        summaryPill(
                            title: "Avg energy",
                            value: averageEnergyLabel,
                            tint: HeartSyncTheme.sage
                        )
                        summaryPill(
                            title: "Avg connection",
                            value: averageConnectionLabel,
                            tint: HeartSyncTheme.coral
                        )
                    }
                    .padding(.vertical, 6)
                }

                Section(selectedFilter.sectionTitle) {
                    if filteredHistory.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(emptyStateTitle)
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                            Text(emptyStateMessage)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            if !trimmedSearchText.isEmpty {
                                Button("Clear search") {
                                    searchText = ""
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(HeartSyncTheme.blush)
                            } else if selectedFilter != .all {
                                Button("Show all moments") {
                                    selectedFilter = .all
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(HeartSyncTheme.blush)
                            }
                        }
                        .padding(.vertical, 10)
                        .listRowBackground(Color.white.opacity(0.72))
                        // .contain, not .combine: combining would hide the
                        // Clear search / Show all moments button from VoiceOver.
                        .accessibilityElement(children: .contain)
                    } else {
                        ForEach(filteredHistory) { item in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(store.dateContextLabel(for: item.date))
                                        .font(.headline)
                                        .accessibilityAddTraits(.isHeader)
                                        .accessibilityLabel(momentAccessibilityText(for: item))
                                    Spacer()
                                    Text("\(item.connection)/5 connected")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(connectionTint(for: item))
                                }

                                Text(item.note.isEmpty ? "No note was captured for this day." : item.note)
                                    .font(.body)

                                Label("Intention: \(item.intention)", systemImage: "sparkles")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)

                                Label("Energy \(item.energy)/5", systemImage: "bolt.heart")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                if let partner = item.partnerResponse {
                                    Divider()
                                    Label("Both checked in", systemImage: "person.2.fill")
                                        .font(.subheadline.bold())
                                    Text("Partner: energy \(partner.energy)/5 · connection \(partner.connection)/5")
                                    if !partner.note.isEmpty { Text(partner.note) }
                                    if !partner.intention.isEmpty { Text("Partner's intention: \(partner.intention)") }
                                }

                                ShareLink(
                                    item: momentShareText(for: item),
                                    subject: Text("HeartSync moment"),
                                    message: Text("Shared from HeartSync")
                                ) {
                                    Label("Share this moment", systemImage: "square.and.arrow.up")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(HeartSyncTheme.blush)
                                }
                            }
                            .padding(.vertical, 8)
                            .listRowBackground(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(Color.white.opacity(0.88))
                                    .padding(.vertical, 4)
                            )
                            // .contain, not .combine: combining would hide the
                            // Share this moment link from VoiceOver. The row's
                            // texts are read in order; the summary below is
                            // kept as the row's accessibility value via the
                            // date heading.
                            .accessibilityElement(children: .contain)
                        }
                        .onDelete { offsets in
                            let shown = filteredHistory
                            pendingDeletion = offsets.compactMap { shown.indices.contains($0) ? shown[$0] : nil }
                            confirmingDeletion = !pendingDeletion.isEmpty
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(HeartSyncTheme.background.ignoresSafeArea())
            .accessibilityIdentifier("moments.list")
            .navigationTitle("Moments")
            .searchable(text: $searchText, prompt: "Search notes or intentions")
            .confirmationDialog("Delete selected moments?", isPresented: $confirmingDeletion, titleVisibility: .visible) {
                Button("Delete moments", role: .destructive) {
                    let confirmed = pendingDeletion
                    pendingDeletion = []
                    deletionFailed = !store.deleteCheckIns(at: IndexSet(integersIn: confirmed.indices), from: confirmed)
                }
                Button("Cancel", role: .cancel) { pendingDeletion = [] }
            } message: {
                Text("Saved responses from both people will be removed from the selected moments. Existing backup files will not change.")
            }
            .alert("Could not delete the selected moments", isPresented: $deletionFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Nothing was removed. Check your current draft or review recovery in Profile, then try again.")
            }
        }
    }

    private var summaryLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private var filteredHistory: [DailyCheckIn] {
        let entries: [DailyCheckIn]
        switch selectedFilter {
        case .all:
            entries = store.history
        case .strong:
            entries = store.history.filter { $0.connection >= 4 }
        case .care:
            entries = store.history.filter { $0.connection <= 3 || $0.energy <= 3 }
        }

        let sortedEntries = entries.sorted { lhs, rhs in
            switch sortOrder {
            case .newestFirst:
                return lhs.date > rhs.date
            case .oldestFirst:
                return lhs.date < rhs.date
            }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return sortedEntries }

        return sortedEntries.filter { entry in
            entry.note.localizedCaseInsensitiveContains(query) ||
            entry.intention.localizedCaseInsensitiveContains(query) ||
            (entry.partnerResponse?.note.localizedCaseInsensitiveContains(query) ?? false) ||
            (entry.partnerResponse?.intention.localizedCaseInsensitiveContains(query) ?? false) ||
            store.dateContextLabel(for: entry.date).localizedCaseInsensitiveContains(query)
        }
    }

    private var resultSummary: String {
        let count = filteredHistory.count
        let label = count == 1 ? "moment" : "moments"
        if trimmedSearchText.isEmpty {
            return "\(count) \(label) in \(selectedFilter.title.lowercased())"
        }

        return "\(count) \(label) matching “\(trimmedSearchText)”"
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasCustomViewState: Bool {
        selectedFilter != .all || !trimmedSearchText.isEmpty || sortOrder != .newestFirst
    }

    private var bestConnectionEntry: DailyCheckIn? {
        store.history.max { lhs, rhs in
            if lhs.connection == rhs.connection {
                return lhs.energy < rhs.energy
            }
            return lhs.connection < rhs.connection
        }
    }

    private var lowestConnectionEntry: DailyCheckIn? {
        store.history.min { lhs, rhs in
            if lhs.connection == rhs.connection {
                return lhs.energy < rhs.energy
            }
            return lhs.connection < rhs.connection
        }
    }

    private func connectionTint(for item: DailyCheckIn) -> Color {
        item.connection >= 4 ? HeartSyncTheme.sage : HeartSyncTheme.blush
    }

    private var emptyStateTitle: String {
        if !trimmedSearchText.isEmpty {
            return "No matching moments"
        }

        switch selectedFilter {
        case .all:
            return "Your story starts here"
        case .strong:
            return "No strong days captured yet"
        case .care:
            return "No lower-energy or lower-connection days right now"
        }
    }

    private var emptyStateMessage: String {
        if !trimmedSearchText.isEmpty {
            return "Try a different word from a note, intention, or date label."
        }

        switch selectedFilter {
        case .all:
            return "Save your first check-in and it will appear here. Add your partner’s perspective when you’re both ready."
        case .strong:
            return "Once a higher-connection day is logged, this filter will make those bright spots easy to revisit."
        case .care:
            return "This filter is for moments that may need a little more repair, honesty, or support."
        }
    }

    private func recapCard(title: String, value: String, symbol: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(value)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    private var averageEnergyLabel: String {
        averageLabel(for: filteredHistory.map(\.energy))
    }

    private var averageConnectionLabel: String {
        averageLabel(for: filteredHistory.map(\.connection))
    }

    private func averageLabel(for values: [Int]) -> String {
        guard !values.isEmpty else { return "--" }
        let average = Double(values.reduce(0, +)) / Double(values.count)
        return String(format: "%.1f/5", average)
    }

    private func summaryPill(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(tint)
            Text(value)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }

    private func momentShareText(for item: DailyCheckIn) -> String {
        """
        HeartSync moment

        Date: \(store.dateContextLabel(for: item.date))
        Energy: \(item.energy)/5
        Connection: \(item.connection)/5

        Note:
        \(item.note.isEmpty ? "No note captured." : item.note)

        Intention:
        \(item.intention.isEmpty ? "No intention captured." : item.intention)
        """
    }

    private func momentAccessibilityText(for item: DailyCheckIn) -> String {
        let note = item.note.isEmpty ? "No note was captured for this day." : item.note
        let intention = item.intention.isEmpty ? "No intention captured." : item.intention
        let partnerText = item.partnerResponse.map { " Partner: energy \($0.energy) out of 5. Connection \($0.connection) out of 5. \($0.note) Intention: \($0.intention)" } ?? ""
        return "\(store.dateContextLabel(for: item.date)). Connection \(item.connection) out of 5. Energy \(item.energy) out of 5. \(note) Intention: \(intention)\(partnerText)"
    }
}

private enum JournalFilter: String, CaseIterable, Identifiable {
    case all
    case strong
    case care

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return "All"
        case .strong:
            return "Strong"
        case .care:
            return "Needs care"
        }
    }

    var sectionTitle: String {
        switch self {
        case .all:
            return "All moments"
        case .strong:
            return "Higher-connection days"
        case .care:
            return "Days needing extra care"
        }
    }
}

private enum JournalSortOrder: String, CaseIterable, Identifiable {
    case newestFirst
    case oldestFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newestFirst:
            return "Newest first"
        case .oldestFirst:
            return "Oldest first"
        }
    }
}

struct JournalView_Previews: PreviewProvider {
    static var previews: some View {
        HeartSyncPreview {
            JournalView()
        }
    }
}
