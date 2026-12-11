import FirebaseAuth
import SwiftUI

/// Top-level router. Shows Login when logged out, HomeView when logged in.
struct RootView: View {

    @EnvironmentObject var auth: AuthViewModel
    @State private var successMessage: String? = nil
    @State private var pendingRegistration: RegistrationRequest?
    @State private var registrationDestination: RegistrationRequest?
    @State private var showAdminSignIn = false

    private var signedInRole: RequiredAppRole? {
        guard !auth.isLoadingRole, let user = auth.user, let profile = auth.profile,
              profile.uid == user.uid, profile.active else { return nil }
        return auth.role.flatMap(RequiredAppRole.init(rawValue:))
    }

    var body: some View {
        Group {
            if auth.isLoadingRole {
                ProgressView("Loading account…")
                    .tint(HTXTheme.primaryPurple)
            } else if signedInRole != nil {
                NavigationStack {
                    HomeView()
                        .navigationDestination(item: $registrationDestination) { request in
                            MemberManagementView(registrationRequest: request)
                                .id(request)
                        }
                }
            } else {
                LoginView(successMessage: $successMessage, reviewingRegistration: pendingRegistration != nil)
            }
        }
        .background { SubtleHTXBackground() }
        .onOpenURL { url in
            guard let request = RegistrationRequest(reviewLink: url.absoluteString) else { return }
            pendingRegistration = request
            reviewPendingRegistration()
        }
        .onChange(of: signedInRole) { _, role in
            if role != .admin { registrationDestination = nil }
            reviewPendingRegistration()
        }
        .alert("Administrator sign-in required", isPresented: $showAdminSignIn) {
            Button("Sign Out", role: .destructive) { auth.logout() }
            Button("Cancel", role: .cancel) { pendingRegistration = nil }
        } message: {
            Text("Sign in with an administrator account to review this request.")
        }
    }

    private func reviewPendingRegistration() {
        guard let request = pendingRegistration, let signedInRole else { return }
        guard signedInRole == .admin else {
            showAdminSignIn = true
            return
        }
        pendingRegistration = nil
        registrationDestination = request
    }
}
