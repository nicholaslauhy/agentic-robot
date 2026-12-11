import SwiftUI

struct HomeView: View {
    @EnvironmentObject var auth: AuthViewModel
    @ObservedObject private var notificationService = AdminNotificationService.shared

    @State private var navigateToNP299 = false
    @State private var navigateToSecCom = false
    @State private var navigateToFuel = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                if !auth.hasUsername { usernameNotice }

                if !auth.isLoadingRole {
                    DashboardPrompt(message: auth.isAdmin
                        ? "What would you like to manage?"
                        : "What would you like to do today?")

                    if auth.isAdmin {
                        adminSections
                    } else {
                        memberSections
                    }
                    damageReviewSection
                }
            }
            .frame(maxWidth: 720)
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background { SubtleHTXBackground().ignoresSafeArea() }
        .navigationBarBackButtonHidden(true)
        .tint(HTXTheme.primaryPurple)
        .navigationDestination(isPresented: $navigateToNP299) {
            LoggedInView()
                .requiresRole(.member)
        }
        .navigationDestination(isPresented: $navigateToSecCom) {
            SecComPreDrivingChecklistView {
                navigateToSecCom = false
            }
            .requiresRole(.member)
        }
        .navigationDestination(isPresented: $navigateToFuel) {
            FuelRefuelView {
                navigateToFuel = false
            }
            .requiresRole(.member)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(auth.hasUsername ? "Welcome, \(auth.currentUsername)" : "Welcome")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(HTXTheme.primaryPurple)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(auth.isAdmin ? "Administrator" : "Member")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if auth.isAdmin { notifications }

            Button("Logout") { auth.logout() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.red)
        }
    }

    private var notifications: some View {
        NavigationLink {
            AdminNotificationsView()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "bell.fill")
                    .font(.headline)
                    .foregroundStyle(HTXTheme.primaryPurple)
                    .frame(width: 38, height: 38)
                    .background(HTXTheme.primaryPurple.opacity(0.09), in: Circle())

                if notificationService.unreadCount > 0 {
                    Text(notificationService.unreadCount > 99 ? "99+" : "\(notificationService.unreadCount)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(.red, in: Capsule())
                        .offset(x: 4, y: -3)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Notifications, \(notificationService.unreadCount) unread")
    }

    private var usernameNotice: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(auth.isAdmin
                ? "Your username has not been set. Add it in Manage Accounts before submitting a form."
                : "Your username has not been set. Ask an administrator to update your account before submitting a form."
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var adminSections: some View {
        DashboardSection("Member Management") {
            dashboardLink("Manage Accounts", subtitle: "Create and manage team accounts", icon: "person.badge.plus.fill") {
                MemberManagementView()
            }
        }

        DashboardSection("Follow-ups") {
            dashboardLink("Pre-driving Follow-up", subtitle: "Review damage and decide whether NP299 is required", icon: "checklist.checked") {
                AdminChecklistReviewView()
            }
            dashboardLink("Refuel Follow-up", subtitle: "Review and complete submitted refuel forms", icon: "fuelpump.circle.fill") {
                AdminFuelFollowUpView()
            }
        }

        DashboardSection("Vehicles & Reports") {
            dashboardLink("Vehicle Management", subtitle: "Update vehicle status and review vehicle history", icon: "car.2.fill") {
                AdminVehicleManagementView()
            }
            dashboardLink("View Existing Reports", subtitle: "Browse and search submitted reports", icon: "folder.fill") {
                ReportsListView()
            }
            dashboardLink("Scan Report Barcode", subtitle: "Retrieve a report using its barcode", icon: "barcode.viewfinder") {
                ReportScannerView()
            }
        }
    }

    @ViewBuilder private var memberSections: some View {
        DashboardSection("New Reports") {
            ForEach(ReportType.allCases) { type in
                ReportTypeCard(type: type) {
                    switch type {
                    case .np299: navigateToNP299 = true
                    case .secCom: navigateToSecCom = true
                    case .fuelRefuel: navigateToFuel = true
                    }
                }
            }
        }

        DashboardSection("Report History") {
            dashboardLink("My Reports", subtitle: "Track your submissions, decisions and officer notes", icon: "folder.badge.person.crop") {
                MemberReportsView()
            }
        }
    }

    private var damageReviewSection: some View {
        DashboardSection("Damage Review & Training") {
            dashboardLink("Damage Detection Review", subtitle: "Review and correct scratch and dent detections", icon: "viewfinder.rectangular") {
                CarDamageTestView()
            }
            .accessibilityIdentifier("open-car-damage-test")

            dashboardLink(
                "Annotation History",
                subtitle: auth.isAdmin ? "Browse submitted photos, reviewer names and annotations" : "See your submitted photos and annotations",
                icon: "clock.arrow.circlepath"
            ) {
                AnnotationHistoryView()
            }
            .accessibilityIdentifier("open-annotation-history")
        }
    }

    private func dashboardLink<Destination: View>(
        _ title: String, subtitle: String, icon: String, @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination) {
            HomeActionRow(icon: icon, title: title, subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }
}

private struct DashboardPrompt: View {
    let message: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedText = ""

    var body: some View {
        Text(message)
            .hidden()
            .overlay(alignment: .topLeading) {
                Text(reduceMotion ? message : displayedText)
            }
            .font(.title2.weight(.bold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(message)
            .accessibilityAddTraits(.isHeader)
            .task(id: message) {
                displayedText = reduceMotion ? message : ""
                guard !reduceMotion else { return }
                for character in message {
                    try? await Task.sleep(for: .milliseconds(22))
                    guard !Task.isCancelled else { return }
                    displayedText.append(character)
                }
            }
    }
}

private struct DashboardSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(HTXTheme.primaryPurple)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 8) { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Shared Action Row
private struct HomeActionRow: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.white)
                .frame(width: 46, height: 46)
                .background(
                    LinearGradient(
                        colors: [HTXTheme.primaryPurple, HTXTheme.secondaryPurple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.primary)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(HTXTheme.primaryPurple)
                .accessibilityHidden(true)
        }
        .padding()
        .subtleHTXCard()
    }
}
