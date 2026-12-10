import SwiftUI

/// The six-digit email verification step. The backend issues no session until
/// it confirms the code, so "signed in" only appears after a real success.
struct OtpVerificationView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pending: PendingVerification
    var onChangeEmail: () -> Void

    @State private var code = ""
    @State private var busy = false
    @State private var resending = false
    @State private var error: String?
    @State private var notice: String?
    @FocusState private var codeFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            PageHeading(
                eyebrow: "Verify email",
                title: "Check your inbox.",
                subtitle: "Enter the six-digit code we sent to \(pending.maskedEmail). It works once and expires in ten minutes."
            )

            FormaCard(style: .raised) {
                Overline(text: "Six-digit code")
                OtpCodeField(code: $code, focus: $codeFocused)

                if let error {
                    ErrorBanner(message: error)
                }
                if let notice {
                    NoticeBanner(message: notice, systemImage: "envelope.badge", accent: true)
                }

                PrimaryButton(
                    title: "Verify email",
                    systemImage: "checkmark.shield",
                    isLoading: busy,
                    isDisabled: code.count != 6 || busy || resending
                ) {
                    verify()
                }

                resendRow
                FormaDivider()
                TextButton(title: "Use a different email") {
                    codeFocused = false
                    model.cancelPendingVerification()
                    onChangeEmail()
                }
            }

            NoticeBanner(
                message: "The code is checked by the Forma backend. The app never treats a registration as complete until that check succeeds.",
                systemImage: "lock.shield"
            )
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Verify") { verify() }
                    .fontWeight(.semibold)
                    .disabled(code.count != 6 || busy || resending)
            }
        }
        .task {
            guard !reduceMotion else {
                codeFocused = true
                return
            }
            try? await Task.sleep(for: .milliseconds(350))
            codeFocused = true
        }
    }

    private var resendRow: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(ceil(pending.resendAvailableAt.timeIntervalSince(context.date))))
            HStack(spacing: Spacing.sm) {
                if seconds > 0 {
                    Image(systemName: "clock")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textTertiary)
                    Text("Resend available in \(seconds)s")
                        .font(FormaFont.bodyFont(12.5))
                        .foregroundStyle(palette.textSecondary)
                } else if resending {
                    ProgressView()
                        .tint(palette.accentText)
                    Text("Sending a new code…")
                        .font(FormaFont.bodyFont(12.5))
                        .foregroundStyle(palette.textSecondary)
                } else {
                    TextButton(title: "Resend code") { resend() }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 24)
        }
    }

    private func verify() {
        guard code.count == 6, !busy else { return }
        busy = true
        error = nil
        notice = nil
        Task {
            defer { busy = false }
            do {
                try await model.verifyPendingOtp(code: code)
                codeFocused = false
                Haptics.success()
            } catch {
                Haptics.warning()
                self.error = message(for: error)
                if let apiError = error as? APIError,
                   ["otp_expired", "otp_attempts_exceeded"].contains(apiError.code) {
                    code = ""
                }
                codeFocused = true
            }
        }
    }

    private func resend() {
        guard !resending, !busy else { return }
        resending = true
        error = nil
        notice = nil
        Task {
            defer { resending = false }
            do {
                try await model.resendPendingOtp()
                code = ""
                notice = "A new six-digit code was sent."
                codeFocused = true
                Haptics.success()
            } catch {
                Haptics.warning()
                self.error = message(for: error)
            }
        }
    }

    private func message(for error: Error) -> String {
        guard let apiError = error as? APIError else {
            return error.localizedDescription
        }
        switch apiError.code {
        case "invalid_otp":
            return "That code is incorrect. Check the digits and try again."
        case "otp_expired":
            return "That code has expired. Request a new one below."
        case "otp_attempts_exceeded":
            return "Too many incorrect attempts. Request a new code below."
        case "otp_cooldown", "otp_rate_limited", "rate_limited":
            return apiError.message
        default:
            return apiError.message
        }
    }
}

private struct OtpCodeField: View {
    @Binding var code: String
    var focus: FocusState<Bool>.Binding

    @Environment(\.formaPalette) private var palette

    var body: some View {
        ZStack {
            HStack(spacing: Spacing.sm) {
                ForEach(0..<6, id: \.self) { index in
                    digitBox(index: index)
                }
            }
            .accessibilityHidden(true)

            TextField(
                "",
                text: Binding(
                    get: { code },
                    set: { raw in
                        code = String(raw.filter(\.isNumber).prefix(6))
                    }
                )
            )
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused(focus)
            .foregroundStyle(.clear)
            .tint(.clear)
            .frame(height: 56)
            .accessibilityLabel("Six-digit verification code")
            .accessibilityValue("\(code.count) of 6 digits entered")
        }
    }

    private func digitBox(index: Int) -> some View {
        let filled = index < code.count
        let active = focus.wrappedValue && index == min(code.count, 5)
        return RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
            .fill(palette.input)
            .frame(height: 56)
            .overlay {
                Text(digit(at: index))
                    .font(.system(size: 24, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.text)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                    .strokeBorder(
                        active ? palette.accentBorder : palette.border,
                        lineWidth: active ? 1.5 : 1
                    )
            }
            .opacity(filled || active ? 1 : 0.85)
    }

    private func digit(at index: Int) -> String {
        guard index < code.count else { return "" }
        let position = code.index(code.startIndex, offsetBy: index)
        return String(code[position])
    }
}
