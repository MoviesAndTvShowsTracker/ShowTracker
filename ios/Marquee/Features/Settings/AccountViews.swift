import PhotosUI
import SwiftUI

struct EditProfileView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var oldEmail = ""
    @State private var password = ""
    @State private var problem: String?
    @State private var busy = false
    @State private var filled = false
    @State private var picked: PhotosPickerItem?
    @State private var photo: UIImage?

    var body: some View {
        let moving = ProfileEdit.needsPassword(original: oldEmail, edited: email)
        AccountForm(title: "Your details", button: "Save", busy: busy, ready: email.contains("@") && (!moving || !password.isEmpty)) {
            await save(moving)
        } fields: {
            PhotosPicker(selection: $picked, matching: .images) {
                PhotoLabel(photo: photo, name: firstName)
            }
            .buttonStyle(PressableRowStyle())
            HouseTextField(title: "First name", text: $firstName, content: .givenName)
            HouseTextField(title: "Last name", text: $lastName, content: .familyName)
            HouseTextField(title: "Email", text: $email, problem: moving ? nil : problem, content: .emailAddress, keyboard: .emailAddress)
            if moving {
                HouseTextField(title: "Your password, to change your email", text: $password, secure: true, problem: problem, content: .password)
                AccountNote("Signed up with Apple or Google? Use Forgot password on the sign-in screen to make one first.")
            }
        }
        .onAppear {
            guard !filled else { return }
            filled = true
            photo = ProfileAvatarStore.load()
            firstName = auth.profile?.firstName ?? auth.session?.firstName ?? ""
            lastName = auth.profile?.lastName ?? ""
            email = auth.profile?.email ?? auth.session?.email ?? ""
            oldEmail = email
        }
        // Picking another photo drops the one still on its way.
        .task(id: picked) { await usePicked() }
        .onChange(of: password) { problem = nil }
        .onChange(of: email) { problem = nil }
    }

    private func usePicked() async {
        guard let picked else { return }
        do {
            guard let data = try await picked.loadTransferable(type: Data.self),
                  let small = await Task.detached(operation: { ProfileAvatarStore.shrink(data) }).value
            else { throw CocoaError(.fileReadCorruptFile) }
            guard !Task.isCancelled else { return }
            try ProfileAvatarStore.save(small)
            photo = small
        } catch {
            guard !Task.isCancelled else { return }
            Haptics.error()
            Feedback.failed("Couldn't use that photo. Try another one.")
        }
    }

    private func save(_ moving: Bool) async {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            try await auth.updateProfile(firstName: firstName, lastName: lastName, email: email, phone: auth.profile?.phonenumber ?? "", currentPassword: moving ? password : nil)
            Haptics.seat()
            Feedback.done("Saved")
            dismiss()
        } catch {
            Haptics.error()
            problem = error.localizedDescription
        }
    }
}

private struct PhotoLabel: View {
    @Environment(\.marqueeTheme) private var theme
    let photo: UIImage?
    let name: String

    var body: some View {
        HStack(spacing: 16) {
            Avatar(photo: photo, name: name, size: 84)
            Text(photo == nil ? "Add a photo" : "Change your photo").houseText(.row).foregroundStyle(theme.ink)
        }
        .contentShape(Rectangle())
    }
}

struct ChangePasswordView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var new = ""
    @State private var problem: String?
    @State private var busy = false

    var body: some View {
        AccountForm(title: "Password", button: "Change password", busy: busy, ready: !current.isEmpty && new.count >= 6) {
            await change()
        } fields: {
            HouseTextField(title: "Password now", text: $current, secure: true, problem: problem, content: .password)
            HouseTextField(title: "New password, 6 characters or more", text: $new, secure: true, content: .newPassword)
            AccountNote("Signed up with Apple or Google? You don't need one. To make one, use Forgot password on the sign-in screen.")
        }
        .onChange(of: current) { problem = nil }
    }

    private func change() async {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            try await auth.changePassword(current: current, newPassword: new)
            Haptics.seat()
            Feedback.done("Password changed")
            dismiss()
        } catch {
            Haptics.error()
            problem = error.localizedDescription
        }
    }
}

private struct AccountNote: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).houseText(.caption).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true) }
}

/// Fields with one button that stays above the keyboard.
private struct AccountForm<Fields: View>: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let button: String
    let busy: Bool
    let ready: Bool
    let action: () async -> Void
    @ViewBuilder let fields: Fields

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { fields }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Button { Task { await action() } } label: {
                ZStack {
                    Text(button).opacity(busy ? 0 : 1)
                    if busy { ProgressView().tint(theme.onFill) }
                }
            }
            .buttonStyle(HousePillStyle(wide: true))
            .disabled(busy || !ready)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(theme.ground)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}
