import FirebaseAuth
import FirebaseFirestore
import SwiftUI

/// Lets an administrator confirm the reviewer for a single legacy photo.
struct LegacyAnnotationReviewerPicker: View {
    private struct Account: Identifiable {
        let id: String
        let name: String
        let email: String
    }

    let onLink: (AnnotationReviewerOption) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var accounts: [Account] = []
    @State private var selection: Account?
    @State private var search = ""
    @State private var loading = true
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        let currentUserID = Auth.auth().currentUser?.uid
        NavigationStack {
            List {
                Section("Link an older review") {
                    Text("Confirm who annotated this specific photo before you link it to their account.")
                        .foregroundStyle(.secondary)
                    if let error { Text(error).foregroundStyle(.red) }
                    if loading { ProgressView("Loading accounts…") }
                }
                ForEach(accounts.filter(matchesSearch)) { account in
                    Button {
                        selection = account
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(account.name).foregroundStyle(.primary)
                                if !account.email.isEmpty && account.email != account.name {
                                    Text(account.email).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                            if account.id == currentUserID {
                                Text("You")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(HTXTheme.primaryPurple)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(HTXTheme.primaryPurple.opacity(0.09), in: Capsule())
                                    .fixedSize()
                            }
                        }
                    }
                    .disabled(saving)
                }
            }
            .searchable(text: $search, prompt: "Find an account")
            .navigationTitle("Link Reviewer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
            }
            .alert(
                "Link this reviewer?",
                isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } }),
                presenting: selection
            ) { account in
                Button("Link Reviewer") { Task { await link(account) } }
                Button("Cancel", role: .cancel) {}
            } message: { account in
                Text("This photo will appear in \(account.name)’s Annotation History.")
            }
            .interactiveDismissDisabled(saving)
            .task { await loadAccounts() }
        }
    }

    private func matchesSearch(_ account: Account) -> Bool {
        search.isEmpty || account.name.localizedCaseInsensitiveContains(search) || account.email.localizedCaseInsensitiveContains(search)
    }

    private func loadAccounts() async {
        defer { loading = false }
        do {
            let snapshot = try await Firestore.firestore().collection("users").getDocuments()
            accounts = snapshot.documents.compactMap { document in
                let profile = document.data()
                let role = (profile["role"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard profile["active"] as? Bool ?? true, role == "member" || role == "admin" else { return nil }
                let email = profile["email"] as? String ?? ""
                let name = ["username", "displayName", "name", "email"].compactMap {
                    (profile[$0] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                }.first { !$0.isEmpty } ?? document.documentID
                return Account(id: document.documentID, name: name, email: email)
            }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } catch {
            if !Task.isCancelled { self.error = "Could not load accounts. Close and reopen the picker to try again." }
        }
    }

    private func link(_ account: Account) async {
        saving = true
        error = nil
        defer { saving = false }
        do {
            try await onLink(AnnotationReviewerOption(id: account.id, name: account.name))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
