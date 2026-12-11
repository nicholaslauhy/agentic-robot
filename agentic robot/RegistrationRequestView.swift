import SwiftUI

struct RegistrationRequestView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var fullName = ""
    @State private var email: String
    @State private var details = ""
    @State private var isSending = false
    @State private var retryDraft: RegistrationEmail?
    @State private var error: String?
    let onSent: () -> Void

    init(initialEmail: String, onSent: @escaping () -> Void) {
        _email = State(initialValue: initialEmail)
        self.onSent = onSent
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(spacing: 18) {
                        labelledField("Name") {
                            TextField("Enter your full name", text: $fullName)
                                .textContentType(.name)
                        }
                        labelledField("Email") {
                            TextField("Enter your email address", text: $email)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        labelledField("Reason") {
                            TextField("Enter your reason or team (optional)", text: $details, axis: .vertical)
                                .lineLimit(2...5)
                                .onChange(of: details) { _, value in
                                    if value.count > 500 { details = String(value.prefix(500)) }
                                }
                        }
                    }
                    .disabled(isSending)

                    Text("Your name, email and any details you add will be emailed to the administrator.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Button {
                        Task { await sendRequest() }
                    } label: {
                        Text(isSending ? "Sending…" : "Send Request")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 28)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 10))
                    .controlSize(.large)
                    .disabled(isSending)

                    if let error {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: 440)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background { SubtleHTXBackground() }
            .tint(HTXTheme.primaryPurple)
            .navigationTitle("Request an Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .disabled(isSending)
                }
            }
            .interactiveDismissDisabled(isSending)
        }
    }

    private func labelledField<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .accessibilityHidden(true)

            content()
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 50)
                .background(HTXTheme.softPurpleCard, in: shape)
                .overlay { shape.strokeBorder(HTXTheme.softPurpleBorder, lineWidth: 1) }
                .accessibilityLabel(title)
        }
    }

    private func sendRequest() async {
        guard !isSending else { return }
        error = nil
        guard let request = RegistrationRequest(name: fullName, email: email) else {
            error = "Enter your full name and a valid email address."
            return
        }
        let newDraft = RegistrationEmail(request: request, details: details)
        let draft = retryDraft.flatMap {
            $0.request == request && $0.details == newDraft.details ? $0 : nil
        } ?? newDraft
        retryDraft = draft
        isSending = true
        defer { isSending = false }
        do {
            try await draft.send()
            onSent()
            dismiss()
        } catch RegistrationEmail.DeliveryError.dailyLimit {
            error = "The daily account request limit has been reached."
        } catch RegistrationEmail.DeliveryError.sending {
            error = "This request is still being sent. Please try again shortly."
        } catch {
            self.error = "We couldn’t confirm that the account request was sent. Please try again."
        }
    }
}
