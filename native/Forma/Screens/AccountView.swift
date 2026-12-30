import SwiftUI

/// The remote Forma account, kept deliberately separate from the on-device
/// training profile. Signing in never moves, merges or rewrites local data.
struct AccountView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette

    private enum Mode: String, CaseIterable, Identifiable {
        case signIn
        case createAccount

        var id: String { rawValue }
        var title: String { self == .signIn ? "Sign in" : "Create account" }
    }

    @State private var mode: Mode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var forgotPassword = false
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var resetPassword = ""
    @State private var confirmResetPassword = ""
    @State private var deletePassword = ""
    @State private var confirmingDelete = false
    @State private var confirmingSignOut = false
    @State private var didAttemptSubmit = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if model.pendingVerification == nil {
                    VStack(spacing: Spacing.sm) {
                        BrandMark(size: 56, color: palette.accentText)
                        Text("Forma account.")
                            .font(FormaFont.displayFont(30, weight: .bold))
                            .foregroundStyle(palette.text)
                        Text("Optional. An account connects Community and sync across devices. Your training profile stays on this device either way.")
                            .font(FormaFont.bodyFont(14))
                            .foregroundStyle(palette.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                }
                if let notice = model.accountNotice {
                    NoticeBanner(message: notice, systemImage: "checkmark.circle", accent: true)
                }
                if let error {
                    ErrorBanner(message: error)
                }
                if let hint = AppConfig.current.configurationHint {
                    NoticeBanner(message: hint, systemImage: "wifi.exclamationmark")
                }
                if !model.isAccountAvailable {
                    unavailableCard
                } else if let pending = model.pendingVerification {
                    OtpVerificationView(pending: pending) {
                        error = nil
                    }
                } else if let token = model.pendingPasswordResetToken {
                    resetCard(token: token)
                } else if let account = model.remoteAccount {
                    signedInCard(account)
                    securityCard
                    signOutCard
                    dangerZone(account)
                } else {
                    signedOutCard
                }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xxxl)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(FormaBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .navigationBarBackButtonHidden(false)
        .toolbarBackground(.hidden, for: .navigationBar)
        .confirmationDialog(
            "Sign out of this account?",
            isPresented: $confirmingSignOut,
            titleVisibility: .visible
        ) {
            Button("Sign out", role: .destructive) {
                Task {
                    busy = true
                    await model.signOutAccount()
                    busy = false
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your training data stays on this device.")
        }
    }

    // MARK: - Backend missing

    private var unavailableCard: some View {
        FormaCard(style: .raised) {
            Image(systemName: "network.slash")
                .font(.system(size: 28))
                .foregroundStyle(palette.accentText)
            Text("Accounts need the Forma backend")
                .font(FormaFont.displayFont(18, weight: .semibold))
                .foregroundStyle(palette.text)
            Text("This build has no backend URL, so there is nothing to sign in to. The app is fully usable without an account: plans, workouts, check-ins and reminders are stored in the on-device database.")
                .font(FormaFont.bodyFont(13))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Signed out

    private var signedOutCard: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            SegmentedControl(
                options: Mode.allCases.map(\.title),
                selectedIndex: Mode.allCases.firstIndex(of: mode) ?? 0
            ) { index in
                mode = Mode.allCases[index]
                error = nil
                didAttemptSubmit = false
            }

            FormaCard {
                if mode == .createAccount {
                    FormaTextField(
                        label: "Display name",
                        placeholder: "How members see you",
                        text: $name,
                        capitalization: .words,
                        contentType: .name,
                        isInvalid: didAttemptSubmit && nameProblem != nil,
                        message: didAttemptSubmit ? nameProblem : nil
                    )
                }
                FormaTextField(
                    label: "Email",
                    placeholder: "you@example.com",
                    text: $email,
                    keyboard: .emailAddress,
                    capitalization: .never,
                    contentType: .username,
                    isInvalid: didAttemptSubmit && emailProblem != nil,
                    message: didAttemptSubmit ? emailProblem : nil
                )
                FormaTextField(
                    label: "Password",
                    placeholder: mode == .signIn ? "Your password" : "At least 10 characters",
                    text: $password,
                    secure: true,
                    capitalization: .never,
                    contentType: mode == .signIn ? .password : .newPassword,
                    isInvalid: didAttemptSubmit && passwordProblem != nil,
                    message: didAttemptSubmit ? passwordProblem : nil
                )
                PrimaryButton(
                    title: mode.title,
                    systemImage: mode == .signIn ? "arrow.right.circle" : "person.badge.plus",
                    isLoading: busy,
                    isDisabled: busy
                ) {
                    submit()
                }
            }

            if mode == .signIn {
                TextButton(title: forgotPassword ? "Hide password reset" : "Forgot password?") {
                    forgotPassword.toggle()
                    error = nil
                }
                if forgotPassword {
                    forgotCard
                }
            }

            NoticeBanner(
                message: "Your local training data never moves to the server. Signing in only adds an account for Community and sync.",
                systemImage: "internaldrive"
            )
        }
    }

    private var forgotCard: some View {
        FormaCard {
            Overline(text: "Reset password")
            Text("We will email a reset link if this address has an account. The backend sends it through its configured mail service — no message is faked.")
                .font(FormaFont.bodyFont(12.5))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            FormaTextField(
                label: "Email",
                placeholder: "you@example.com",
                text: $email,
                keyboard: .emailAddress,
                capitalization: .never,
                contentType: .username
            )
            PrimaryButton(
                title: "Send reset link",
                systemImage: "paperplane",
                isLoading: busy,
                isDisabled: !isEmailValid
            ) {
                run {
                    try await model.requestAccountPasswordReset(email: email)
                    forgotPassword = false
                }
            }
        }
    }

    // MARK: - Reset token

    private func resetCard(token: String) -> some View {
        FormaCard {
            Overline(text: "New password")
            Text("This link came from Forma. Choose a new password for your account.")
                .font(FormaFont.bodyFont(12.5))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            FormaTextField(
                label: "New password",
                placeholder: "At least 10 characters",
                text: $resetPassword,
                secure: true,
                capitalization: .never,
                contentType: .newPassword
            )
            FormaTextField(
                label: "Confirm password",
                placeholder: "Repeat the new password",
                text: $confirmResetPassword,
                secure: true,
                capitalization: .never,
                contentType: .newPassword,
                isInvalid: !confirmResetPassword.isEmpty && confirmResetPassword != resetPassword,
                message: confirmResetPassword.isEmpty || confirmResetPassword == resetPassword
                    ? nil
                    : "Passwords do not match."
            )
            PrimaryButton(
                title: "Set new password",
                systemImage: "lock.rotation",
                isLoading: busy,
                isDisabled: resetPassword.count < 10 || resetPassword != confirmResetPassword
            ) {
                run {
                    try await model.confirmAccountPasswordReset(token: token, password: resetPassword)
                    resetPassword = ""
                    confirmResetPassword = ""
                }
            }
            TextButton(title: "Cancel") {
                model.pendingPasswordResetToken = nil
            }
        }
    }

    // MARK: - Signed in

    private func signedInCard(_ account: AppUser) -> some View {
        FormaCard {
            HStack {
                Overline(text: "Signed in")
                Spacer()
                TagLabel(
                    text: account.emailVerified ? "Verified" : "Unverified",
                    color: account.emailVerified ? palette.accentText : palette.warning
                )
            }
            Text(account.email ?? "—")
                .font(FormaFont.displayFont(19, weight: .semibold))
                .foregroundStyle(palette.text)
            KeyValueRow(label: "Account ID", value: String(account.id.prefix(8)))
            if !account.emailVerified {
                FormaDivider()
                NoticeBanner(
                    message: "Confirm your email so Community can trust this account and you can recover it.",
                    systemImage: "envelope.badge"
                )
                SecondaryButton(title: "Enter verification code", systemImage: "number.square", isDisabled: busy) {
                    if let email = account.email {
                        model.beginVerification(email: email)
                    }
                }
            }
        }
    }

    private var securityCard: some View {
        FormaCard {
            Overline(text: "Password")
            FormaTextField(
                label: "Current password",
                placeholder: "Your current password",
                text: $currentPassword,
                secure: true,
                capitalization: .never,
                contentType: .password
            )
            FormaTextField(
                label: "New password",
                placeholder: "At least 10 characters",
                text: $newPassword,
                secure: true,
                capitalization: .never,
                contentType: .newPassword
            )
            FormaTextField(
                label: "Confirm new password",
                placeholder: "Repeat the new password",
                text: $confirmPassword,
                secure: true,
                capitalization: .never,
                contentType: .newPassword,
                isInvalid: !confirmPassword.isEmpty && confirmPassword != newPassword,
                message: confirmPassword.isEmpty || confirmPassword == newPassword
                    ? nil
                    : "Passwords do not match."
            )
            PrimaryButton(
                title: "Update password",
                systemImage: "lock",
                isLoading: busy,
                isDisabled: currentPassword.isEmpty || newPassword.count < 10 || newPassword != confirmPassword
            ) {
                run {
                    try await model.changeAccountPassword(current: currentPassword, new: newPassword)
                    currentPassword = ""
                    newPassword = ""
                    confirmPassword = ""
                }
            }
        }
    }

    private var signOutCard: some View {
        SecondaryButton(
            title: "Sign out",
            systemImage: "rectangle.portrait.and.arrow.right",
            isDisabled: busy
        ) {
            confirmingSignOut = true
        }
    }

    private func dangerZone(_ account: AppUser) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            SectionHeader(title: "Delete account")
            FormaCard {
                Text("Deleting the account removes \(account.email ?? "this account") from the backend and signs out every device. Local training data on this device is not touched.")
                    .font(FormaFont.bodyFont(12.5))
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if confirmingDelete {
                    FormaTextField(
                        label: "Confirm with your password",
                        placeholder: "Account password",
                        text: $deletePassword,
                        secure: true,
                        capitalization: .never,
                        contentType: .password
                    )
                    PrimaryButton(
                        title: "Delete account permanently",
                        systemImage: "trash",
                        isLoading: busy,
                        isDisabled: deletePassword.isEmpty
                    ) {
                        run {
                            try await model.deleteRemoteAccount(password: deletePassword)
                            deletePassword = ""
                            confirmingDelete = false
                        }
                    }
                    TextButton(title: "Keep account") {
                        confirmingDelete = false
                        deletePassword = ""
                    }
                } else {
                    SecondaryButton(title: "Delete account", systemImage: "trash", destructive: true) {
                        confirmingDelete = true
                        error = nil
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private var isEmailValid: Bool {
        let value = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.contains("@") && value.contains(".") && !value.hasSuffix(".")
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var nameProblem: String? {
        guard mode == .createAccount else { return nil }
        return trimmedName.isEmpty ? "Enter the name members will see." : nil
    }

    private var emailProblem: String? {
        if email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter your email address."
        }
        return isEmailValid ? nil : "Enter a valid email address."
    }

    private var passwordProblem: String? {
        if password.isEmpty { return "Enter your password." }
        if mode == .createAccount && password.count < 10 {
            return "Use at least 10 characters."
        }
        return nil
    }

    private func submit() {
        didAttemptSubmit = true
        let problems = [nameProblem, emailProblem, passwordProblem].compactMap { $0 }
        guard problems.isEmpty else {
            error = "Check the highlighted fields and try again."
            return
        }
        run {
            if mode == .createAccount {
                _ = try await model.createAccount(name: name, email: email, password: password)
            } else {
                try await model.signInAccount(email: email, password: password)
            }
            password = ""
            didAttemptSubmit = false
        }
    }

    private func run(_ operation: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await operation()
                Haptics.success()
            } catch let apiError as APIError where
                apiError.isOffline && AppConfig.current.backendUnreachableOnThisDevice {
                // The configuration banner above already explains this exact
                // failure; a second red banner would only repeat it.
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
