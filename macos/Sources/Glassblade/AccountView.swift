import SwiftUI

struct SignIn: View {
    let session: MatrixSession
    @ViewState private var server = UserDefaults.standard.string(forKey: "Homeserver") ?? ""
    @ViewState private var user = ""
    @ViewState private var password = ""
    @FocusState private var focus: Field?
    private enum Field { case server, user, password }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Sign in to Matrix").font(.largeTitle.bold())
                if let phase = session.browserPhase {
                    browserProgress(phase)
                } else {
                    Group {
                        if session.stopped {
                            Button("Try Again") { session.start() }
                                .keyboardShortcut(.defaultAction)
                        } else if let options = session.resolvedServer {
                            methods(options)
                        } else if !session.busy || !server.isEmpty {
                            Text("Enter your homeserver to check its sign-in options.")
                                .foregroundStyle(.secondary)
                            TextField("Server name or HTTPS address", text: $server)
                                .focused($focus, equals: .server)
                                .onAppear { focus = .server }
                                .onSubmit(discover)
                            Button("Continue", action: discover)
                                .keyboardShortcut(.defaultAction)
                                .buttonStyle(.borderedProminent)
                                .disabled(server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .disabled(session.busy)
                    if session.busy {
                        ProgressView().controlSize(.small)
                    } else if let error = session.failure {
                        Text(error.description).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .controlSize(.large)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.center)
            .frame(width: 330)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private func methods(_ options: LoginOptions) -> some View {
        VStack(spacing: 6) {
            Text("Homeserver").foregroundStyle(.secondary)
            Text(options.homeserver).fontWeight(.medium).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        if options.sso || options.oauth {
            Text("Finish signing in using your default browser.")
                .foregroundStyle(.secondary)
            Button {
                startBrowser(options.sso ? .sso : .oauth)
            } label: {
                Label(
                    options.sso ? "Sign In with SSO" : "Sign In with Browser",
                    systemImage: "arrow.up.forward.app")
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            if options.sso && options.oauth {
                Button("Sign In with OAuth") { startBrowser(.oauth) }
            }
        }
        if options.password {
            VStack(spacing: 10) {
                TextField("Username", text: $user)
                    .focused($focus, equals: .user)
                    .onSubmit { focus = .password }
                SecureField("Password", text: $password)
                    .focused($focus, equals: .password)
                    .onSubmit(submit)
            }
            .onAppear { if !options.sso && !options.oauth { focus = .user } }
            Button("Sign In with Password", action: submit)
                .keyboardShortcut(options.sso || options.oauth ? nil : .defaultAction)
                .disabled(user.isEmpty || password.isEmpty)
        }
        Button("Change Server") {
            user = ""
            password = ""
            session.changeServer()
        }
        .buttonStyle(.link)
    }

    @ViewBuilder private func browserProgress(_ phase: MatrixSession.BrowserPhase) -> some View {
        ProgressView().controlSize(.small)
        switch phase {
        case .starting: Text("Preparing browser sign-in…")
        case .waiting: Text("Complete sign-in in your browser, then return to Glassblade.")
        case .cancelling: Text("Cancelling sign-in…")
        }
        Button("Cancel", action: session.cancelBrowser)
            .keyboardShortcut(.cancelAction)
            .disabled(phase == .cancelling)
    }

    private func startBrowser(_ method: BrowserMethod) {
        password = ""
        session.beginBrowser(method)
    }

    private func discover() {
        let input = server.trimmingCharacters(in: .whitespacesAndNewlines)
        if !input.isEmpty { session.discover(input) }
    }

    private func submit() {
        guard !user.isEmpty, !password.isEmpty else { return }
        session.login(user, password: password)
        password = ""
    }
}

struct AccountMenu: View {
    let workspace: Workspace
    let logout: () -> Void
    let openSettings: (SettingsTab?) -> Void
    @ViewState private var confirming = false

    var body: some View {
        Menu {
            Text(workspace.user)
            if workspace.security.hasIncomingRequest {
                Button("Review Verification Request…", systemImage: "lock.shield") {
                    openSettings(.encryption)
                }
            } else if workspace.security.ready && !workspace.security.verified {
                Button("Verify Session…", systemImage: "lock.shield") {
                    openSettings(.encryption)
                }
            }
            Button("Settings…", systemImage: "gearshape") {
                openSettings(nil)
            }
            Divider()
            Button("Sign Out…", role: .destructive) { confirming = true }
        } label: {
            HStack {
                Image(systemName: "person.crop.circle").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(workspace.user).lineLimit(1)
                        if workspace.security.ready {
                            Image(
                                systemName: workspace.security.verified
                                    ? "checkmark.shield" : "exclamationmark.shield"
                            )
                            .font(.caption)
                            .foregroundStyle(workspace.security.verified ? .green : .orange)
                            .accessibilityLabel(
                                workspace.security.verified
                                    ? "Session verified" : "Session not verified")
                        }
                    }
                    Text(workspace.sync.title).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .menuStyle(.borderlessButton)
        .padding(12)
        .confirmationDialog("Sign out of Glassblade?", isPresented: $confirming) {
            Button("Sign Out", role: .destructive, action: logout)
        } message: {
            Text(
                "This removes your local store, device keys and drafts. Make sure you can recover your encrypted history on another device."
            )
        }
    }
}
