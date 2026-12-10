import Foundation

struct AccountUser: Codable, Equatable, Sendable {
    let id: String
    let email: String
    let displayName: String?
    let emailVerified: Bool
}

struct AccountRegistration: Sendable {
    let user: AccountUser
    /// Whether the backend accepted the message for delivery, so the UI can say
    /// "check your inbox" without guessing.
    let otpSent: Bool
    let resendAfterSeconds: Int
    let expiresInSeconds: Int
}

struct OtpResendResult: Sendable {
    let accepted: Bool
    let resendAfterSeconds: Int
}

private struct AuthEnvelope: Decodable {
    let user: AccountUser
    let tokens: AuthTokens
}

private struct RegistrationEnvelope: Decodable {
    let user: AccountUser
    let otpSent: Bool
    let resendAfterSeconds: Int
    let expiresInSeconds: Int
}

private struct ResendOtpEnvelope: Decodable {
    let status: String
    let resendAfterSeconds: Int
}

private struct UserEnvelope: Decodable {
    let user: AccountUser
}

/// The remote account on the Forma backend. It is deliberately separate from the
/// on-device training profile: signing in never moves or rewrites local data.
actor AccountService: AuthProviding {
    private let client: APIClient
    private var cachedUser: AccountUser?
    private var subscribers: [UUID: AsyncStream<AppUser?>.Continuation] = [:]

    init(client: APIClient) {
        self.client = client
        Task { [weak self] in await self?.installTokenObserver() }
    }

    // MARK: - AuthProviding

    func currentUser() async -> AppUser? {
        await currentAccount().map(appUser)
    }

    func currentAccount() async -> AccountUser? {
        guard await client.currentTokens() != nil else {
            cachedUser = nil
            return nil
        }
        if let cachedUser {
            return cachedUser
        }
        do {
            let response: UserEnvelope = try await client.send(.get("api/v1/auth/me"))
            cachedUser = response.user
            return response.user
        } catch let error as APIError where error.isUnauthorized {
            await client.clearTokens()
            cachedUser = nil
            return nil
        } catch {
            return nil
        }
    }

    nonisolated func authChanges() -> AsyncStream<AppUser?> {
        AsyncStream { continuation in
            let id = UUID()
            Task { await self.addSubscriber(id: id, continuation: continuation) }
        }
    }

    func signIn(email: String, password: String) async throws {
        let request = try APIRequest.post(
            "api/v1/auth/login",
            body: ["email": email, "password": password],
            authenticated: false
        )
        let response: AuthEnvelope = try await client.send(request)
        await adopt(response)
    }

    func signUp(name: String, email: String, password: String) async throws {
        _ = try await register(name: name, email: email, password: password)
    }

    /// Creates the account but does not sign in: the backend issues tokens only
    /// after the six-digit code has been verified.
    func register(name: String, email: String, password: String) async throws -> AccountRegistration {
        let request = try APIRequest.post(
            "api/v1/auth/register",
            body: ["email": email, "password": password, "displayName": name],
            authenticated: false
        )
        let response: RegistrationEnvelope = try await client.send(request)
        return AccountRegistration(
            user: response.user,
            otpSent: response.otpSent,
            resendAfterSeconds: response.resendAfterSeconds,
            expiresInSeconds: response.expiresInSeconds
        )
    }

    /// Exchanges the emailed code for a session. The tokens are stored in the
    /// Keychain only after the backend confirms the code.
    func verifyOtp(email: String, code: String) async throws -> AccountUser {
        let request = try APIRequest.post(
            "api/v1/auth/verify-otp",
            body: ["email": email, "code": code],
            authenticated: false
        )
        let response: AuthEnvelope = try await client.send(request)
        await adopt(response)
        return response.user
    }

    func resendOtp(email: String) async throws -> OtpResendResult {
        let request = try APIRequest.post(
            "api/v1/auth/resend-otp",
            body: ["email": email],
            authenticated: false
        )
        let response: ResendOtpEnvelope = try await client.send(request)
        return OtpResendResult(
            accepted: response.status == "accepted",
            resendAfterSeconds: response.resendAfterSeconds
        )
    }

    func signOut() async throws {
        try? await client.sendNoContent(.post("api/v1/auth/logout"))
        await client.clearTokens()
        cachedUser = nil
        broadcast(nil)
    }

    func resetPassword(email: String) async throws {
        let request = try APIRequest.post(
            "api/v1/auth/password-reset",
            body: ["email": email],
            authenticated: false
        )
        try await client.sendNoContent(request)
    }

    func changePassword(current: String, new: String) async throws {
        let request = try APIRequest.post(
            "api/v1/auth/change-password",
            body: ["currentPassword": current, "newPassword": new]
        )
        try await client.sendNoContent(request)
    }

    func deleteAccount(password: String) async throws {
        let request = try APIRequest.delete(
            "api/v1/auth/account",
            body: ["password": password]
        )
        try await client.sendNoContent(request)
        await client.clearTokens()
        cachedUser = nil
        broadcast(nil)
    }

    // MARK: - Password reset completion

    func confirmPasswordReset(token: String, password: String) async throws {
        let request = try APIRequest.post(
            "api/v1/auth/password-reset/confirm",
            body: ["token": token, "password": password],
            authenticated: false
        )
        try await client.sendNoContent(request)
        await client.clearTokens()
        cachedUser = nil
        broadcast(nil)
    }

    // MARK: - Helpers

    private func adopt(_ response: AuthEnvelope) async {
        await client.store(response.tokens)
        cachedUser = response.user
        broadcast(appUser(response.user))
    }

    private func installTokenObserver() async {
        await client.setTokenObserver { [weak self] tokens in
            guard tokens == nil else { return }
            Task { await self?.signedOutRemotely() }
        }
    }

    private func signedOutRemotely() async {
        cachedUser = nil
        broadcast(nil)
    }

    private func addSubscriber(id: UUID, continuation: AsyncStream<AppUser?>.Continuation) {
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(id) }
        }
        if let cachedUser {
            continuation.yield(appUser(cachedUser))
        }
    }

    private func removeSubscriber(_ id: UUID) {
        subscribers[id] = nil
    }

    private func broadcast(_ user: AppUser?) {
        for continuation in subscribers.values {
            continuation.yield(user)
        }
    }

    private func appUser(_ account: AccountUser) -> AppUser {
        AppUser(id: account.id, email: account.email, emailVerified: account.emailVerified)
    }
}
