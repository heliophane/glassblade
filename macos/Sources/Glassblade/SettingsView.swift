import AppKit
import SwiftUI

struct SettingsView: View {
    let session: MatrixSession
    @Bindable var preferences: AppPreferences

    var body: some View {
        TabView(selection: $preferences.selectedSettingsTab) {
            AppearanceSettingsTab(preferences: preferences)
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
                .tag(SettingsTab.appearance)

            EncryptionSettingsTab(workspace: session.workspace)
                .tabItem { Label("Encryption", systemImage: "lock.shield") }
                .tag(SettingsTab.encryption)
        }
        .frame(width: 540, height: 480)
    }
}

private struct AppearanceSettingsTab: View {
    @Bindable var preferences: AppPreferences
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private let columns = [GridItem(.adaptive(minimum: 88), spacing: 10)]

    var body: some View {
        Form {
            Section("Outgoing Message Bubbles") {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                    ForEach(BubbleColor.allCases) { color in
                        let selected = preferences.outgoingBubbleColor == color
                        Button {
                            preferences.outgoingBubbleColor = color
                        } label: {
                            VStack(spacing: 5) {
                                ZStack {
                                    Circle()
                                        .fill(color.fill(for: colorScheme, contrast: colorSchemeContrast))
                                        .frame(width: 28, height: 28)
                                        .overlay {
                                            if selected {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.bold())
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                    if selected {
                                        Circle()
                                            .strokeBorder(.primary, lineWidth: 2)
                                            .frame(width: 34, height: 34)
                                    }
                                }
                                .frame(width: 36, height: 36)
                                Text(color.title)
                                    .font(.caption)
                                    .foregroundStyle(selected ? .primary : .secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(color.title) bubble color")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)

                HStack {
                    Spacer()
                    Button("Reset to Default") {
                        preferences.resetAppearance()
                    }
                    .disabled(preferences.outgoingBubbleColor == .green)
                }
            }

            Section("Preview") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Everything set for today’s review?")
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(Color.primary)
                            .background {
                                UnevenRoundedRectangle(
                                    topLeadingRadius: 16, bottomLeadingRadius: 16,
                                    bottomTrailingRadius: 16, topTrailingRadius: 16
                                )
                                .fill(Color(nsColor: .quaternaryLabelColor))
                            }
                        Spacer(minLength: 48)
                    }
                    HStack {
                        Spacer(minLength: 48)
                        Text("Yes, just wrapped up the final draft.")
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(Color.white)
                            .background {
                                UnevenRoundedRectangle(
                                    topLeadingRadius: 16, bottomLeadingRadius: 16,
                                    bottomTrailingRadius: 16, topTrailingRadius: 16
                                )
                                .fill(
                                    preferences.outgoingBubbleColor.fill(
                                        for: colorScheme, contrast: colorSchemeContrast))
                            }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .formStyle(.grouped)
    }
}

private struct EncryptionSettingsTab: View {
    let workspace: Workspace?

    var body: some View {
        if let workspace {
            EncryptionDetailsView(workspace: workspace)
        } else {
            ContentUnavailableView(
                "Not Signed In",
                systemImage: "lock.shield",
                description: Text(
                    "Sign in to a Matrix account to verify this session and manage encryption keys."
                )
            )
        }
    }
}

private struct EncryptionDetailsView: View {
    @Bindable var workspace: Workspace
    @ViewState private var enteringRecoveryKey = false
    @ViewState private var recoveryKeyInput = ""
    @FocusState private var focusingRecoveryField: Bool

    var body: some View {
        Form {
            if !workspace.isLive {
                Section {
                    Label(
                        "Offline preview · Verification changes apply to sample data only.",
                        systemImage: "info.circle"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }

            if let generatedKey = workspace.generatedRecoveryKey {
                recoveryKeyGeneratedSection(generatedKey)
            } else if enteringRecoveryKey {
                recoveryEntrySection
            } else {
                sessionSection
            }

            if workspace.securityBusy || workspace.securityError != nil {
                Section {
                    if workspace.securityBusy {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Working securely…").foregroundStyle(.secondary)
                        }
                    }
                    if let error = workspace.securityError {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(error.description)
                                .font(.callout)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Button("Dismiss") { workspace.clearSecurityError() }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }

            devicesSection
        }
        .formStyle(.grouped)
        .onChange(of: workspace.recoveryCompletedCount) {
            recoveryKeyInput = ""
            enteringRecoveryKey = false
        }
        .onChange(of: workspace.epoch) {
            recoveryKeyInput = ""
            enteringRecoveryKey = false
        }
        .onDisappear {
            recoveryKeyInput = ""
            enteringRecoveryKey = false
        }
    }

    private func recoveryKeyGeneratedSection(_ key: String) -> some View {
        Section("Save Your Recovery Key") {
            Text(
                "This recovery key is shown once. Keep it somewhere safe so you can verify new sessions and restore encrypted messages."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            Text(key)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 8))

            HStack {
                Button("Copy Recovery Key") {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(key, forType: .string)
                }
                Spacer()
                Button("I Saved My Recovery Key") {
                    workspace.acknowledgeRecoveryKey()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var recoveryEntrySection: some View {
        Section("Verify with Recovery Key") {
            Text(
                "Enter the recovery key or passphrase you saved when setting up secure backup. This verifies your session and restores encrypted message history."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            SecureField("Recovery key or passphrase", text: $recoveryKeyInput)
                .textFieldStyle(.roundedBorder)
                .focused($focusingRecoveryField)
                .disabled(workspace.securityBusy)
                .onAppear { focusingRecoveryField = true }
                .onSubmit(submitRecoveryKey)

            HStack {
                Button("Cancel") {
                    recoveryKeyInput = ""
                    enteringRecoveryKey = false
                    workspace.clearSecurityError()
                }
                .disabled(workspace.securityBusy)

                Spacer()

                Button("Verify", action: submitRecoveryKey)
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        workspace.securityBusy
                            || recoveryKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
            }
        }
    }

    private var sessionSection: some View {
        Section("This Session") {
            if !workspace.security.ready {
                if workspace.security.failed {
                    HStack {
                        Label(
                            "Encryption status could not be loaded.",
                            systemImage: "exclamationmark.triangle"
                        )
                        Spacer()
                        Button("Retry") { workspace.refreshSecurity() }
                            .disabled(!workspace.isLive || workspace.securityBusy)
                    }
                } else {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Checking encryption and backup…").foregroundStyle(.secondary)
                    }
                }
            } else if workspace.security.verified {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Session Verified").fontWeight(.semibold)
                        Text("Cross-signing is active and this session is trusted.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "checkmark.shield.fill").foregroundStyle(.green)
                }
            } else {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Session Not Verified").fontWeight(.semibold)
                        Text(
                            workspace.verificationWasCancelled
                                ? "Verification was cancelled. Choose a method below to try again."
                                : "Verify this session to confirm your encryption keys and unlock encrypted message history."
                        )
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.shield").foregroundStyle(.orange)
                }
            }

            if let flow = workspace.visibleVerification {
                verificationFlowCard(flow)
            }

            if workspace.security.ready {
                verificationActions
            }
        }
    }

    @ViewBuilder
    private var verificationActions: some View {
        let security = workspace.security
        if !security.verified && !security.verificationInProgress {
            if security.hasIdentity && security.hasOtherSignedDevice {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Verify with Another Device").fontWeight(.medium)
                        Text("Compare emojis on a phone or computer where you’re already signed in.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Verify…") { workspace.verifySelf() }
                        .buttonStyle(.borderedProminent)
                        .disabled(workspace.securityBusy)
                }
            } else if security.hasIdentity {
                Text("No other signed-in session is available to approve this device.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if security.backupExists || (security.hasIdentity && !security.hasOtherSignedDevice) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Verify with Recovery Key").fontWeight(.medium)
                        Text("Enter the recovery key or passphrase saved for your account.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Enter Key…") {
                        workspace.clearSecurityError()
                        enteringRecoveryKey = true
                    }
                    .disabled(workspace.securityBusy)
                }
            }
        } else if security.verified && security.backupExists && !security.recoveryEnabled {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Encrypted Message Backup").fontWeight(.medium)
                    Text("Restore older encrypted keys using your recovery key.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Restore History…") {
                    workspace.clearSecurityError()
                    enteringRecoveryKey = true
                }
                .disabled(workspace.securityBusy)
            }
        }

        if security.canSetupBackup {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Set Up Encryption & Recovery").fontWeight(.medium)
                    Text("Create your cross-signing identity and a one-time recovery key.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Set Up…") { workspace.setupBackup() }
                    .buttonStyle(.borderedProminent)
                    .disabled(workspace.securityBusy)
            }
        }
    }

    private func verificationFlowCard(_ flow: SecurityVerification) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(
                    systemName: flow.phase == .done ? "checkmark.circle.fill" : "lock.shield"
                )
                .foregroundStyle(flow.phase == .done ? Color.green : Color.accentColor)
                .font(.title3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(flowTitle(flow)).fontWeight(.semibold)
                    Text(flowDetail(flow))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if flow.phase == .emojis && !flow.emojis.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(flow.emojis.enumerated()), id: \.offset) { _, emoji in
                        VStack(spacing: 4) {
                            Text(emoji.symbol)
                                .font(.system(size: 28))
                            Text(emoji.description)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(emoji.description)
                    }
                }
                .padding(.vertical, 6)
            }

            HStack {
                if flow.phase == .waiting || flow.phase == .confirmed {
                    ProgressView().controlSize(.small)
                }
                Spacer()
                flowButtons(flow)
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func flowButtons(_ flow: SecurityVerification) -> some View {
        switch flow.phase {
        case .requested:
            Button("Decline") { workspace.cancelVerification() }
                .disabled(workspace.securityBusy)
            Button("Accept") { workspace.acceptVerification() }
                .buttonStyle(.borderedProminent)
                .disabled(workspace.securityBusy)
        case .waiting, .confirmed:
            if flow.isSelf && workspace.security.backupExists && !workspace.security.verified {
                Button("Use Recovery Key Instead") {
                    workspace.cancelVerification()
                    enteringRecoveryKey = true
                }
                .disabled(workspace.securityBusy)
            }
            Button("Cancel") { workspace.cancelVerification() }
                .disabled(workspace.securityBusy)
        case .emojis:
            Button("They Don’t Match") { workspace.cancelVerification(mismatch: true) }
                .disabled(workspace.securityBusy)
            Button("They Match") { workspace.confirmVerification() }
                .buttonStyle(.borderedProminent)
                .disabled(workspace.securityBusy)
        case .done:
            Button("Done") { workspace.dismissVerificationResult() }
        case .cancelled:
            EmptyView()
        }
    }

    private var devicesSection: some View {
        Section {
            if workspace.security.devices.isEmpty {
                Text(
                    workspace.security.ready
                        ? "No sessions reported by the server." : "Loading sessions…"
                )
                .foregroundStyle(.secondary)
            } else {
                ForEach(workspace.security.devices) { device in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(device.displayName).fontWeight(.medium)
                                if device.current {
                                    Text("This session")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if device.name != nil && device.name != device.id {
                                Text(device.id)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text(deviceStatusLabel(device))
                                .font(.caption)
                                .foregroundStyle(
                                    device.verified && workspace.security.verified
                                        ? Color.green : Color.secondary)
                        }
                        Spacer()
                        if !device.current && workspace.security.verified && !device.verified
                            && !workspace.security.verificationInProgress
                        {
                            Button("Verify") { workspace.verifyDevice(device.id) }
                                .disabled(workspace.securityBusy)
                        }
                    }
                }
            }
            if workspace.security.limited {
                Text("Showing the first 128 sessions.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text("Signed-In Sessions")
                Spacer()
                Button("Refresh") { workspace.refreshSecurity() }
                    .buttonStyle(.borderless)
                    .disabled(!workspace.isLive || workspace.securityBusy)
            }
        }
    }

    private func submitRecoveryKey() {
        let key = recoveryKeyInput
        recoveryKeyInput = ""
        _ = workspace.recover(withKey: key)
    }

    private func flowTitle(_ flow: SecurityVerification) -> String {
        switch flow.phase {
        case .requested:
            flow.isSelf
                ? "Verification Request from Another Device"
                : "\(flow.otherUser) Wants to Verify"
        case .waiting:
            flow.isSelf ? "Waiting for Other Device" : "Waiting for \(flow.otherUser)"
        case .emojis:
            "Compare Emojis"
        case .confirmed:
            "Almost Done"
        case .done:
            flow.isSelf ? "Session Verified" : "Verified"
        case .cancelled:
            "Verification Cancelled"
        }
    }

    private func flowDetail(_ flow: SecurityVerification) -> String {
        switch flow.phase {
        case .requested:
            "Accept to compare verification emojis on both screens."
        case .waiting:
            flow.isSelf
                ? "Accept the verification prompt on another signed-in session. The emojis will appear here."
                : "Waiting for them to accept the request."
        case .emojis:
            "Confirm that these emojis appear in the same order on the other device."
        case .confirmed:
            "Confirm on the other device to finish."
        case .done:
            flow.isSelf
                ? "Encrypted messages will become readable as keys arrive."
                : "Messages from \(flow.otherUser) are now trusted."
        case .cancelled:
            "You can start verification again."
        }
    }

    private func deviceStatusLabel(_ device: SecurityDevice) -> String {
        if device.verified && workspace.security.verified {
            return "Verified"
        }
        if device.current {
            return "Not verified"
        }
        if !workspace.security.verified {
            return "Status unknown until this session is verified"
        }
        return "Not verified"
    }
}
