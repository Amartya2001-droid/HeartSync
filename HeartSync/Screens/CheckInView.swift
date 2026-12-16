import SwiftUI

struct CheckInView: View {
    @EnvironmentObject private var store: HeartSyncStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showSavedState = false
    @State private var showCoupleCheckIn = false
    @FocusState private var focusedField: Field?
    private enum Field: Hashable { case note, intention }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Daily relationship check-in")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(HeartSyncTheme.ink)
                        .accessibilityAddTraits(.isHeader)

                    Text("Keep it light. The goal is awareness, not perfection.")
                        .font(.body)
                        .foregroundStyle(.secondary)

                    sliderCard(
                        title: "How is your energy today?",
                        subtitle: "Low energy is useful to name early so support can be more intentional.",
                        value: $store.todayEnergy,
                        accent: HeartSyncTheme.coral
                    )

                    sliderCard(
                        title: "How connected do you feel?",
                        subtitle: "This helps spot drift before it turns into distance.",
                        value: $store.todayConnection,
                        accent: HeartSyncTheme.blush
                    )

                    coachingCard

                    if let todayCheckIn = store.todayCheckIn {
                        existingCheckInCard(todayCheckIn)
                    }

                    reflectionCard

                    if showSavedState { savedConfirmationCard }
                    if let message = store.recoveryMessage { Text(message).foregroundStyle(.red) }

                }
                .padding(20)
                .padding(.bottom, 28)
            }
            .background(HeartSyncTheme.background.ignoresSafeArea())
            .navigationTitle("Check-In")
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button(buttonTitle) {
                        focusedField = nil
                        showSavedState = store.submitCheckIn()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HeartSyncTheme.ink)
                    .disabled(store.recoveryMessage != nil || showSavedState)
                    .accessibilityIdentifier("checkIn.save")
                    .accessibilityHint(store.recoveryMessage != nil
                        ? "Unavailable while saved data needs recovery in Profile."
                        : "Saves your ratings, reflection and intention on this device.")
                    if showSavedState {
                        Button("Continue together") { showCoupleCheckIn = true }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("checkIn.continueTogether")
                            .accessibilityHint("Pass the device to your partner so they can add their own perspective with consent.")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(10)
                .background(.regularMaterial)
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .accessibilityIdentifier("keyboard.done")
                }
            }
            .onChange(of: store.todayNote) { _, value in
                if value.count > 2000 { store.todayNote = String(value.prefix(2000)) }
                showSavedState = false
            }
            .onChange(of: store.todayIntention) { _, value in
                if value.count > 500 { store.todayIntention = String(value.prefix(500)) }
                showSavedState = false
            }
            .onChange(of: store.todayEnergy) { _, _ in showSavedState = false }
            .onChange(of: store.todayConnection) { _, _ in showSavedState = false }
            .sheet(isPresented: $showCoupleCheckIn) { CoupleCheckInView() }
            .onAppear {
                showSavedState = false
            }
        }
    }

    private var buttonTitle: String {
        if showSavedState {
            return "Saved for today"
        }

        return store.hasCompletedTodayCheckIn ? "Update today’s check-in" : "Save today’s check-in"
    }

    private var savedConfirmationCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .accessibilityHidden(true)
                .font(.title3.weight(.semibold))
                .foregroundStyle(HeartSyncTheme.sage)
                .frame(width: 42, height: 42)
                .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text("Saved for today")
                    .font(.headline)
                    .foregroundStyle(HeartSyncTheme.ink)
                Text("Home, Moments, and the weekly summary now reflect this check-in.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Check-in saved")
        .accessibilityValue("Today's entry was saved and reflected across Home, Moments, and the weekly summary.")
    }

    private func existingCheckInCard(_ checkIn: DailyCheckIn) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Already checked in today")
                .font(.title3.weight(.semibold))
                .foregroundStyle(HeartSyncTheme.ink)
                .accessibilityAddTraits(.isHeader)

            Text("You can adjust the sliders or replace the note and intention below. Saving again will update today’s entry.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 14) {
                Label("Energy \(checkIn.energy)/5", systemImage: "bolt.heart.fill")
                Label("Connection \(checkIn.connection)/5", systemImage: "heart.fill")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(HeartSyncTheme.blush)

            pairedLayout {
                Button("Use saved values") {
                    store.loadTodayCheckInIntoDraft()
                    showSavedState = false
                }
                .buttonStyle(.borderedProminent)
                .tint(HeartSyncTheme.blush)

                Button("Start fresh") {
                    store.clearDraft()
                    showSavedState = false
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        // .contain, not .combine: combining would hide the Use saved values /
        // Start fresh buttons from VoiceOver.
        .accessibilityElement(children: .contain)
    }

    private var coachingCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "lightbulb.max.fill")
                .accessibilityHidden(true)
                .font(.title3.weight(.semibold))
                .foregroundStyle(HeartSyncTheme.coral)
                .frame(width: 42, height: 42)
                .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(store.draftCoachingTitle)
                    .font(.headline)
                    .foregroundStyle(HeartSyncTheme.ink)
                Text(store.draftCoachingMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Coaching hint")
        .accessibilityValue("\(store.draftCoachingTitle). \(store.draftCoachingMessage)")
    }

    private var reflectionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What mattered today?")
                .font(.title3.weight(.semibold))
                .foregroundStyle(HeartSyncTheme.ink)

            if isDraftMostlyEmpty {
                starterCard
            }

            TextField("One sentence about the day, tension, or a bright moment", text: $store.todayNote, axis: .vertical)
                .focused($focusedField, equals: .note)
                .accessibilityIdentifier("checkIn.note")
                .accessibilityLabel("Reflection")
                .accessibilityHint("Optional. One sentence about the day, tension, or a bright moment. Drafts save automatically.")
                .textFieldStyle(.plain)
                .padding(16)
                .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            if !trimmedNote.isEmpty {
                inlineDraftAction(title: "Clear reflection") {
                    store.todayNote = ""
                    showSavedState = false
                }
            }

            suggestionRow(
                title: "Quick reflection prompts",
                suggestions: store.notePromptSuggestions,
                action: store.applyNoteSuggestion
            )

            TextField("Today’s intention", text: $store.todayIntention, axis: .vertical)
                .focused($focusedField, equals: .intention)
                .accessibilityIdentifier("checkIn.intention")
                .accessibilityLabel("Today’s intention")
                .accessibilityHint("Optional. One small intention to carry into the evening.")
                .textFieldStyle(.plain)
                .padding(16)
                .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            if !trimmedIntention.isEmpty {
                inlineDraftAction(title: "Clear intention") {
                    store.todayIntention = ""
                    showSavedState = false
                }
            } else {
                inlineDraftAction(title: "Use default intention") {
                    store.restoreDefaultIntention()
                    showSavedState = false
                }
            }

            suggestionRow(
                title: "Quick intention ideas",
                suggestions: store.intentionSuggestions,
                action: store.applyIntentionSuggestion
            )

            draftStatusRow

            Label("Drafts save automatically while you type.", systemImage: "checkmark.shield")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .background(HeartSyncTheme.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(HeartSyncTheme.cardBorder, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private var draftStatusRow: some View {
        pairedLayout {
            draftStatusPill(
                title: "Reflection",
                isReady: !trimmedNote.isEmpty,
                detail: trimmedNote.isEmpty ? "Add context" : "\(trimmedNote.count) chars"
            )
            draftStatusPill(
                title: "Intention",
                isReady: !trimmedIntention.isEmpty,
                detail: trimmedIntention.isEmpty ? "Choose next step" : "Ready"
            )
        }
    }

    /// Side-by-side at standard sizes, stacked at accessibility text sizes so
    /// paired controls/pills are not squeezed or truncated.
    private var pairedLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
    }

    private var trimmedNote: String {
        store.todayNote.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedIntention: String {
        store.todayIntention.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isDraftMostlyEmpty: Bool {
        trimmedNote.isEmpty && trimmedIntention.isEmpty
    }

    private var starterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Need a quick starting point?")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(HeartSyncTheme.ink)

            Text("Use one tap to prefill a reflection and intention, then edit it so it sounds like you.")
                .font(.caption)
                .foregroundStyle(.secondary)

            pairedLayout {
                Button("Add reflection") {
                    if let suggestion = store.notePromptSuggestions.first {
                        store.applyNoteSuggestion(suggestion)
                    }
                    showSavedState = false
                }
                .buttonStyle(.borderedProminent)
                .tint(HeartSyncTheme.blush)

                Button("Add intention") {
                    if let suggestion = store.intentionSuggestions.first {
                        store.applyIntentionSuggestion(suggestion)
                    }
                    showSavedState = false
                }
                .buttonStyle(.bordered)
            }
            .font(.caption.weight(.semibold))
        }
        .padding(16)
        .background(Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        // .contain, not .combine: combining would hide the Add reflection /
        // Add intention buttons from VoiceOver.
        .accessibilityElement(children: .contain)
    }

    private func suggestionRow(
        title: String,
        suggestions: [PromptSuggestion],
        action: @escaping (PromptSuggestion) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(suggestions) { suggestion in
                        Button {
                            action(suggestion)
                            showSavedState = false
                        } label: {
                            Text(suggestion.text)
                                .font(.caption)
                                .multilineTextAlignment(.leading)
                                .foregroundStyle(HeartSyncTheme.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .frame(minHeight: 44)
                                .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Fills the field with this starting point. You can edit it before saving.")
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func sliderCard(title: String, subtitle: String, value: Binding<Double>, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(HeartSyncTheme.ink)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(Int(value.wrappedValue.rounded()))/5")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(accent)
            }

            Slider(value: value, in: 1...5, step: 1)
                .tint(accent)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int(value.wrappedValue.rounded())) out of 5")
                .accessibilityHint(subtitle)

            HStack {
                Text("Needs care")
                Spacer()
                Text("Steady")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(20)
        .background(HeartSyncTheme.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(HeartSyncTheme.cardBorder, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private func draftStatusPill(title: String, isReady: Bool, detail: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isReady ? "checkmark.circle.fill" : "circle.dashed")
                .accessibilityHidden(true)
                .foregroundStyle(isReady ? HeartSyncTheme.sage : HeartSyncTheme.coral)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HeartSyncTheme.ink)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.74), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isReady ? "Ready. \(detail)" : "Not ready. \(detail)")
    }

    private func inlineDraftAction(title: String, action: @escaping () -> Void) -> some View {
        HStack {
            Spacer()
            Button(title, action: action)
                .font(.caption.weight(.semibold))
                .foregroundStyle(HeartSyncTheme.blush)
                .frame(minHeight: 44)
        }
    }
}

struct CheckInView_Previews: PreviewProvider {
    static var previews: some View {
        HeartSyncPreview {
            CheckInView()
        }
    }
}
