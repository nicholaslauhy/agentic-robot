import SwiftUI

struct LoginView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedField: Field?
    @State private var email = ""
    @State private var password = ""
    @State private var isPasswordVisible = false
    @State private var showingRegistration = false
    @State private var didSendRegistrationRequest = false

    @Binding var successMessage: String?
    var reviewingRegistration = false

    private enum Field { case email, password }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                Group {
                    if geometry.size.width >= 760 && !dynamicTypeSize.isAccessibilitySize {
                        HStack(spacing: 48) {
                            logo(width: 176)
                                .frame(width: 206)
                            Divider().frame(height: 256)
                            signInForm
                        }
                    } else {
                        VStack(spacing: 26) {
                            logo(width: 124)
                            signInForm
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background { SubtleHTXBackground() }
        .sheet(isPresented: $showingRegistration, onDismiss: showRegistrationConfirmation) {
            RegistrationRequestView(initialEmail: email) {
                didSendRegistrationRequest = true
            }
        }
    }

    private func logo(width: CGFloat) -> some View {
        Image("htx_logo")
            .resizable()
            .scaledToFit()
            .frame(width: width)
            .accessibilityLabel("HTX, Home Team Science and Technology Agency")
    }

    private var signInForm: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let successMessage {
                RegistrationConfirmationBanner(message: successMessage, dismiss: dismissRegistrationConfirmation)
                    .transition(.opacity)
            }

            Text("Sign in")
                .font(.largeTitle.weight(.bold))
                .accessibilityAddTraits(.isHeader)

            if reviewingRegistration {
                Text("Sign in as an administrator to review the account request.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let errorMessage = authViewModel.errorMessage {
                errorBanner(errorMessage)
            }

            credentialField("Email", field: .email) {
                TextField("Email", text: $email, prompt: Text("Enter your email").foregroundStyle(.secondary))
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focusedField, equals: .email)
                    .onSubmit { focusedField = .password }
                    .accessibilityLabel("Email")
            }

            credentialField("Password", field: .password) {
                let prompt = Text("Enter your password").foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Group {
                        if isPasswordVisible {
                            TextField("Password", text: $password, prompt: prompt)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Password", text: $password, prompt: prompt)
                        }
                    }
                    .textContentType(.password)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(handleLogin)
                    .accessibilityLabel("Password")

                    Button {
                        isPasswordVisible.toggle()
                    } label: {
                        Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPasswordVisible ? "Hide password" : "Show password")
                }
            }

            Button(action: handleLogin) {
                Text("Sign in")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 10))
            .controlSize(.large)
            .tint(HTXTheme.primaryPurple)

            Button {
                focusedField = nil
                successMessage = nil
                showingRegistration = true
            } label: {
                Label("Contact your admin to register", systemImage: "envelope")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(HTXTheme.primaryPurple)
        }
        .frame(maxWidth: 380)
    }

    private func credentialField<Content: View>(
        _ label: String, field: Field, @ViewBuilder content: () -> Content
    ) -> some View {
        let outline = RoundedRectangle(cornerRadius: 10)
        return VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.subheadline.weight(.semibold))
                .accessibilityHidden(true)

            content()
                .padding(.leading, 14)
                .padding(.trailing, field == .email ? 14 : 4)
                .frame(minHeight: 50)
                .background(HTXTheme.softPurpleCard, in: outline)
                .overlay {
                    outline.strokeBorder(
                        focusedField == field ? HTXTheme.primaryPurple : HTXTheme.softPurpleBorder,
                        lineWidth: focusedField == field ? 1.5 : 1
                    )
                }
                .tint(HTXTheme.primaryPurple)
        }
    }

    private func errorBanner(_ text: String) -> some View {
        let accent = Color(red: 0.68, green: 0.13, blue: 0.17)
        return Label(text, systemImage: "exclamationmark.circle")
            .font(.subheadline)
            .foregroundStyle(accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
    }

    private func showRegistrationConfirmation() {
        guard didSendRegistrationRequest else { return }
        didSendRegistrationRequest = false
        successMessage = "Account request sent to the administrator."
    }

    private func dismissRegistrationConfirmation() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
            successMessage = nil
        }
    }

    private func handleLogin() {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedEmail.isEmpty, !trimmedPassword.isEmpty else {
            authViewModel.errorMessage = "Please fill in all fields."
            focusedField = trimmedEmail.isEmpty ? .email : .password
            return
        }

        focusedField = nil
        authViewModel.login(email: trimmedEmail, password: trimmedPassword) { success in
            if success { successMessage = nil }
        }
    }
}

private struct RegistrationConfirmationBanner: View {
    private static let duration: TimeInterval = 3

    let message: String
    let dismiss: () -> Void

    @State private var expiresAt: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                    .padding(.vertical, 8)

                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss account request confirmation")
            }

            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let remaining = expiresAt?.timeIntervalSince(timeline.date) ?? Self.duration
                let progress = min(1, max(0, remaining / Self.duration))
                Capsule()
                    .fill(HTXTheme.primaryPurple.opacity(0.13))
                    .overlay {
                        Capsule()
                            .fill(HTXTheme.primaryPurple)
                            .scaleEffect(x: progress, y: 1, anchor: .leading)
                            .opacity(progress)
                    }
                    .frame(height: 3)
            }
            .padding([.horizontal, .bottom], 12)
            .accessibilityHidden(true)
        }
        .foregroundStyle(HTXTheme.primaryPurple)
        .background(HTXTheme.softPurpleControl, in: RoundedRectangle(cornerRadius: 10))
        .task {
            expiresAt = Date().addingTimeInterval(Self.duration)
            AccessibilityNotification.Announcement(message).post()
            do {
                try await Task.sleep(for: .seconds(Self.duration))
                dismiss()
            } catch {
                // Closing the banner cancels its timer.
            }
        }
    }
}
