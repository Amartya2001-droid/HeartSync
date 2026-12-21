import AuthenticationServices
import SwiftUI

/// Account + couple pairing. Optional by design: HeartSync works fully
/// local-first, and this screen explains that before asking for sign-in.
struct PairingView: View {
    @StateObject private var account = AccountViewModel()
    @State private var displayName = ""
    @State private var joinCode = ""
    @State private var currentNonce = ""

    var body: some View {
        Form {
            Section {
                Text("Pairing lets you and your partner each use HeartSync on your own phone and stay in sync. Without an account, everything stays on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            switch account.state {
            case .unconfigured:
                Section("Accounts") {
                    Label("Accounts are not set up yet", systemImage: "person.crop.circle.badge.clock")
                    Text("The backend is built but not connected. Your local data is unaffected.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            case .signedOut:
                Section("Sign in") {
                    SignInWithAppleButton(.signIn) { request in
                        currentNonce = AppleNonce.random()
                        request.requestedScopes = [.fullName, .email]
                        request.nonce = AppleNonce.sha256(currentNonce)
                    } onCompletion: { result in
                        switch result {
                        case .success(let authorization):
                            if let credential = try? AppleCredential(authorization: authorization, nonce: currentNonce) {
                                Task { await account.signIn(credential: credential) }
                            } else {
                                account.errorMessage = AppleSignInError.missingIdentityToken.errorDescription
                            }
                        case .failure:
                            account.errorMessage = AppleSignInError.cancelled.errorDescription
                        }
                    }
                    .frame(height: 48)
                    .accessibilityIdentifier("account.signInWithApple")
                }
            case .signedIn(_, let coupleID):
                Section("Your profile") {
                    TextField("Display name", text: $displayName)
                        .accessibilityIdentifier("account.displayName")
                    Button("Save profile") {
                        Task { await account.saveProfile(displayName: displayName) }
                    }
                    .disabled(displayName.trimmingCharacters(in: .whitespaces).isEmpty || account.isBusy)
                }

                if coupleID == nil {
                    Section("Pair with your partner") {
                        Button("Create an invite code") {
                            Task { await account.createInvite() }
                        }
                        .disabled(account.isBusy)
                        .accessibilityIdentifier("pairing.createInvite")
                        if let code = account.inviteCode {
                            Text(code)
                                .font(.title2.monospaced().bold())
                                .textSelection(.enabled)
                                .accessibilityIdentifier("pairing.inviteCode")
                            Text("Share this code with your partner. It expires in 7 days and works once.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        TextField("Partner's invite code", text: $joinCode)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("pairing.joinCode")
                        Button("Join with code") {
                            Task { await account.joinCouple(code: joinCode) }
                        }
                        .disabled(!PairingCode.isValid(joinCode) || account.isBusy)
                        .accessibilityIdentifier("pairing.join")
                    }
                } else {
                    Section("Paired") {
                        Label("You are paired. Check-ins sync between your phones.",
                              systemImage: "heart.circle.fill")
                    }
                }

                Section {
                    Button("Sign out", role: .destructive) {
                        Task { await account.signOut() }
                    }
                }
            }

            Section("AI features") {
                Text("AI insights are off unless you turn them on. Nothing is sent to an AI service without your explicit consent for each feature.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                ForEach(AIFeature.allCases, id: \.self) { feature in
                    Toggle(featureLabel(feature), isOn: Binding(
                        get: { account.aiConsent.isGranted(feature) },
                        set: { account.aiConsent.set(feature, granted: $0) }))
                }
            }

            if let error = account.errorMessage {
                Section {
                    Text(error)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("account.error")
                }
            }
        }
        .navigationTitle("Account & Pairing")
        .task { await account.refresh() }
        .onChange(of: account.profile?.displayName) { _, name in
            if let name, displayName.isEmpty { displayName = name }
        }
    }

    private func featureLabel(_ feature: AIFeature) -> String {
        switch feature {
        case .insights: return "AI relationship insights"
        case .conversationStarters: return "AI conversation starters"
        case .weeklyReport: return "Weekly relationship report"
        case .conflictAssistant: return "Conflict resolution assistant"
        case .dateIdeas: return "Personalized date ideas"
        }
    }
}
