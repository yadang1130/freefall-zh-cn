import FreefallClient
import FreefallCore
import SwiftUI

struct CustomProviderEditor: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @ViewState var profile: CustomProviderProfile
    @ViewState var apiKey = ""
    @ViewState var replacingKey = false
    @ViewState var message: String?
    @ViewState var error: String?
    @ViewState var models: [String] = []
    @ViewState var working = false
    @ViewState var confirmDelete = false

    init(state: AppState, profile: CustomProviderProfile) {
        self.state = state
        _profile = State(initialValue: profile)
    }

    private var isSaved: Bool { state.customProviders.contains { $0.id == profile.id } }
    private var hasKey: Bool { KeychainStore.has(account: profile.keyAccount) }
    private var otherNames: [String] {
        BrainLaunch.providers.map(\.name) + state.customProviders.filter { $0.id != profile.id }.map(\.normalizedName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(ffText("Provider")) {
                    TextField(ffText("Provider name"), text: $profile.name)
                    TextField(ffText("API base URL"), text: $profile.baseURL)
                    TextField(ffText("Model name"), text: $profile.defaultModel)
                    Picker(ffText("API format"), selection: $profile.apiFormat) {
                        Text(ffText("Chat Completions" )).tag(CustomProviderProfile.APIFormat.chatCompletions)
                        Text(ffText("Responses" )).tag(CustomProviderProfile.APIFormat.responses)
                    }
                    Text(ffText("Use the API base URL ending in /v1. The model must accept screenshots and streaming."))
                        .font(T.callout).foregroundStyle(P.ink2)
                }
                Section(ffText("API key")) {
                    if hasKey && !replacingKey {
                        HStack {
                            Text(ffText("Saved in Keychain"))
                            Spacer()
                            Button(ffText("Replace")) { replacingKey = true }
                        }
                    } else {
                        SecureField(ffText("Paste the API key (optional)"), text: $apiKey)
                        if hasKey {
                            Button(ffText("Keep the saved key")) {
                                apiKey = ""
                                replacingKey = false
                            }
                        }
                    }
                    Text(ffText("The key is stored in your login Keychain and sent only to this API endpoint."))
                        .font(T.callout).foregroundStyle(P.ink2)
                }
                if !models.isEmpty {
                    Section(ffText("Models at this endpoint")) {
                        ForEach(models, id: \.self) { value in
                            Button(value) { profile.defaultModel = value }
                                .font(T.mono)
                        }
                    }
                }
                if let message { Text(message).foregroundStyle(P.ink2) }
                if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                Section {
                    Button {
                        Task { await loadModels() }
                    } label: {
                        if working { ProgressView() } else { Text(ffText("Load models")) }
                    }.disabled(working || profile.validationError(occupiedNames: otherNames) != nil)
                    Button {
                        Task { await testConnection() }
                    } label: {
                        if working { ProgressView() } else { Text(ffText("Test connection")) }
                    }.disabled(working || profile.validationError(occupiedNames: otherNames) != nil)
                }
                if isSaved {
                    Section {
                        Button(ffText("Delete custom provider"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(ffText(isSaved ? "Edit custom provider" : "Add custom provider"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ffText("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ffText("Save"), action: save)
                        .disabled(profile.validationError(occupiedNames: otherNames) != nil)
                }
            }
            .confirmationDialog(ffText("Delete this provider and its saved API key?"), isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button(ffText("Delete custom provider"), role: .destructive) {
                    state.deleteCustomProvider(id: profile.id)
                    dismiss()
                }
                Button(ffText("Cancel"), role: .cancel) {}
            }
            .frame(minWidth: 440, minHeight: 520)
        }
    }

    private func save() {
        let wasSaved = isSaved
        error = nil
        message = nil
        guard profile.validationError(occupiedNames: otherNames) == nil else {
            error = profile.validationError(occupiedNames: otherNames)
            return
        }
        if !apiKey.isEmpty && !KeychainStore.save(apiKey, account: profile.keyAccount) {
            error = ffText("Could not save to Keychain. Try again.")
            return
        }
        guard let problem = state.saveCustomProvider(profile) else {
            if !wasSaved {
                state.provider = profile.normalizedName
                state.model = profile.normalizedModel
            }
            if !apiKey.isEmpty { state.keySaved(account: profile.keyAccount) }
            else if state.provider == profile.normalizedName { state.brainSettingsChanged() }
            dismiss()
            return
        }
        error = problem
    }

    private func loadModels() async {
        error = nil
        message = nil
        working = true
        defer { working = false }
        do {
            try validateForRequest()
            models = try await CustomProviderAPI.models(for: profile, key: effectiveKey)
            message = ffText("Loaded {0} models.", models.count)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func testConnection() async {
        error = nil
        message = nil
        working = true
        defer { working = false }
        do {
            try validateForRequest()
            try await CustomProviderAPI.test(profile, key: effectiveKey)
            message = ffText("The API connection succeeded.")
        } catch {
            self.error = error.localizedDescription
        }
    }

    private var effectiveKey: String? {
        if !apiKey.isEmpty { return apiKey }
        return KeychainStore.read(account: profile.keyAccount)
    }

    private func validateForRequest() throws {
        if let issue = profile.validationError(occupiedNames: otherNames) {
            throw NSError(domain: "FreefallCustomProvider", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: issue])
        }
        guard apiKey.isEmpty || profile.normalizedBaseURL.hasPrefix("https://")
                || Disclosure.isLoopback(host: URL(string: profile.normalizedBaseURL)?.host ?? "") else {
            throw NSError(domain: "FreefallCustomProvider", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: ffText("Use HTTPS for a provider outside this Mac.")])
        }
    }
}
