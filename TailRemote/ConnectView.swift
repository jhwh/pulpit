import SwiftUI
import UniformTypeIdentifiers

struct ConnectView: View {
    @EnvironmentObject private var session: VNCSession
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("remoteHost") private var host = ""
    @AppStorage("remoteUsername") private var username = ""
    @StateObject private var credentials: ConnectionCredentials
    @StateObject private var savedMacs: SavedMacs
    @StateObject private var probe = ScreenSharingProbe()
    @State private var rememberPassword = false
    @State private var draft: SavedMac?
    @State private var showsImporter = false
    @State private var showsHelp = false
    @State private var deleting = false
    @State private var formError: String?
    @FocusState private var focus: Field?
    private let localMac: SavedMac?
    private let passwordContentType: UITextContentType
    private enum Field { case username, password }

    init(passwordStore: any RemotePasswordStoring = KeychainPasswordStore(),
         defaults: UserDefaults = .standard, localMac: SavedMac? = Tailnet.localMac(),
         credentials: ConnectionCredentials? = nil, passwordContentType: UITextContentType = .password) {
        self.localMac = localMac
        self.passwordContentType = passwordContentType
        _credentials = StateObject(wrappedValue: credentials ?? ConnectionCredentials(store: passwordStore))
        _savedMacs = StateObject(wrappedValue: SavedMacs(defaults: defaults))
    }

    private var selected: SavedMac? { savedMacs.matching(host) }
    private var key: RemoteCredentialKey { .init(hostname: host, port: 5900, username: username) }
    private var canConnect: Bool {
        Tailnet.address(host) != nil && !key.username.isEmpty && credentials.isReady
    }

    var body: some View {
        GeometryReader { available in
            let wide = available.size.width >= 880 && !typeSize.isAccessibilitySize
            let compact = available.size.width < 600
            ScrollView {
                VStack(spacing: compact ? 14 : 32) {
                    header
                    Spacer(minLength: 0)
                    let layout = wide ? AnyLayout(HStackLayout(spacing: 64)) : AnyLayout(VStackLayout(spacing: compact ? 24 : 38))
                    layout {
                        machine(compact: compact, wide: wide)
                            .frame(maxWidth: wide ? 470 : 430)
                        if selected != nil { loginCard(compact: compact) }
                        else { firstSetup }
                    }
                    .frame(maxWidth: 1020)
                    Spacer(minLength: 0)
                    if !compact { Spacer().frame(height: 28) }
                }
                .padding(.horizontal, compact ? 20 : 54)
                .padding(.vertical, compact ? 14 : 28)
                .frame(maxWidth: .infinity, minHeight: available.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(PulpitBackground())
        .foregroundStyle(AppTheme.text)
        .tint(AppTheme.accent)
        .onAppear(perform: prepare)
        .onDisappear { probe.reset(); credentials.clearEntry() }
        .onChange(of: key) { _, newKey in
            credentials.select(newKey)
            rememberPassword = credentials.hasSavedPassword
            session.clearError()
            formError = nil
            probe.reset()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { credentials.clearEntry(); probe.reset() }
        }
        .sheet(item: $draft) { mac in
            MacEditor(mac: mac, editing: !mac.hostname.isEmpty) { value in
                savedMacs.remember(hostname: value.hostname, username: value.username, name: value.name)
                select(value)
            }
        }
        .sheet(isPresented: $showsHelp) { HelpView() }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json], onCompletion: importFile)
        .confirmationDialog("Usunąć profil i wszystkie hasła zapisane dla tego Maca?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Usuń z urządzenia", role: .destructive, action: deleteSelected)
            Button("Anuluj", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            PulpitMark()
            Text("Pulpit").font(.title2.weight(.bold))
            Spacer()
            Button { showsHelp = true } label: {
                Label("Pomoc", systemImage: "questionmark.circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("help")
        }
        .frame(maxWidth: 1280)
    }

    private func machine(compact: Bool, wide: Bool) -> some View {
        VStack(spacing: 0) {
            MacIllustration()
                .frame(maxWidth: compact ? 234 : (wide ? 450 : 338))
                .padding(.bottom, compact ? 18 : 30)
            if let selected {
                Menu {
                    Section("Moje komputery") {
                        ForEach(savedMacs.macs) { mac in
                            Button { select(mac) } label: {
                                Label(mac.name, systemImage: selected.id == mac.id ? "checkmark" : "laptopcomputer")
                            }
                            .accessibilityIdentifier("saved-mac-\(mac.id)")
                        }
                    }
                    Button("Edytuj profil", systemImage: "pencil") { draft = selected }
                    addButton
                    importButton
                    Button("Usuń profil", systemImage: "trash", role: .destructive) { deleting = true }
                } label: {
                    HStack(spacing: 10) {
                        Text(selected.name).lineLimit(2).multilineTextAlignment(.center)
                            .font(compact ? .title2.bold() : .largeTitle.bold())
                            .foregroundStyle(AppTheme.text)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.body.weight(.medium)).foregroundStyle(AppTheme.muted)
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("mac-picker")
                HStack(spacing: 8) {
                    Image(systemName: "network")
                    Text("Tailscale")
                    Text("·")
                    Text(host).monospacedDigit()
                }
                .foregroundStyle(AppTheme.muted)
                .font(.subheadline)
                .padding(.top, 4)
                Button {
                    session.clearError()
                    probe.check(host)
                } label: {
                    switch probe.status {
                    case .idle: Label("Sprawdź połączenie", systemImage: "waveform.path.ecg")
                    case .checking: ProgressView().controlSize(.small)
                    case .available: Label("Udostępnianie działa", systemImage: "checkmark.circle.fill")
                    case .failed: Label("Sprawdź ponownie", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(probe.status == .checking)
                .accessibilityIdentifier("check-sharing")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .padding(.top, compact ? 0 : 7)
                if case .failed(let reason) = probe.status {
                    alertLine(reason)
                }
            }
        }
    }

    private var addButton: some View {
        Button("Dodaj Maca", systemImage: "plus") {
            draft = SavedMac(hostname: "", name: "", username: "")
        }.accessibilityIdentifier("add-mac")
    }

    private var importButton: some View {
        Button("Importuj listę Maców", systemImage: "square.and.arrow.down") { showsImporter = true }
            .accessibilityIdentifier("import-macs")
    }

    private var firstSetup: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Dodaj swojego Maca").font(.title.bold())
            Text("W Tailscale skopiuj adres IPv4 Maca. Nazwę konta sprawdzisz poleceniem **whoami** w Terminalu na Macu.")
                .foregroundStyle(AppTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("setup-instructions")
            if let formError { alertLine(formError) }
            VStack(spacing: 8) {
                addButton.buttonStyle(ActionStyle())
                importButton
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .frame(maxWidth: 436)
    }

    private func loginCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 21) {
            Text("Logowanie do Maca")
                .font(.system(.title2, design: .default, weight: .semibold))
            VStack(alignment: .leading, spacing: 9) {
                fieldLabel("Użytkownik")
                field("person") {
                    TextField("Nazwa konta", text: $username)
                        .accessibilityIdentifier("remote-username")
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .username)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                fieldLabel("Hasło")
                field("lock") {
                    SecureField(credentials.hasSavedPassword ? "Zapisane w pęku kluczy" : "Hasło do Maca",
                                text: $credentials.password)
                        .accessibilityIdentifier("remote-password")
                        .textContentType(passwordContentType)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(connect)
                    if credentials.hasSavedPassword && credentials.password.isEmpty {
                        Image(systemName: "key.fill")
                            .foregroundStyle(AppTheme.accent).accessibilityLabel("Zapisane hasło")
                    }
                }
            }
            Toggle("Zapamiętaj hasło", isOn: Binding(get: { rememberPassword }, set: setRemember))
                .font(.subheadline.weight(.medium))
                .accessibilityIdentifier("remember-password")
                .tint(Color(rgb: 0x228575))
            if let message = credentials.errorMessage ?? formError ?? session.lastError {
                alertLine(message)
            }
            Button(action: connect) {
                HStack(spacing: 10) {
                    if credentials.isUnlocking { ProgressView() }
                    Text("Połącz z Makiem")
                    Image(systemName: "arrow.right")
                }
            }
            .disabled(!canConnect)
            .buttonStyle(ActionStyle())
            .accessibilityIdentifier("connect-to-mac")
            if rememberPassword {
                Label("Zapisane hasło wymaga potwierdzenia tożsamości na tym urządzeniu.", systemImage: "lock.shield")
                    .font(.footnote).foregroundStyle(AppTheme.muted)
            }
        }
        .padding(compact ? 21 : 32)
        .frame(maxWidth: 446)
        .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(.white.opacity(0.08)) }
        .shadow(color: .black.opacity(0.13), radius: 32, y: 12)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.muted)
    }

    private func field<Content: View>(_ symbol: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 13) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(AppTheme.muted)
            content()
        }
        .font(.body)
        .padding(.horizontal, 15)
        .frame(minHeight: 52)
        .background(AppTheme.ink.opacity(0.85), in: RoundedRectangle(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.08)) }
    }

    private func alertLine(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle")
            .font(.footnote)
            .foregroundStyle(AppTheme.danger)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("connection-warning")
    }

    private func prepare() {
        savedMacs.seedIfNeeded(localMac)
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            do { try savedMacs.importPendingFile(at: documents.appendingPathComponent("TailscaleMacs.json")) }
            catch { formError = "Nie można odczytać listy Maców." }
        }
        if let current = selected ?? savedMacs.macs.first { select(current) }
    }

    private func select(_ mac: SavedMac) {
        focus = nil
        host = mac.hostname
        username = mac.username
        probe.reset()
        credentials.select(key)
        rememberPassword = credentials.hasSavedPassword
    }

    private func deleteSelected() {
        guard let mac = selected, credentials.forget(for: key, allAccounts: true) else { return }
        savedMacs.remove(mac)
        host = ""
        username = ""
        if let first = savedMacs.macs.first { select(first) }
    }

    private func importFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            try savedMacs.importMacs(handle.read(upToCount: 1_048_577) ?? Data())
            formError = nil
            if let current = selected ?? savedMacs.macs.first { select(current) }
        } catch {
            formError = "Wybierz plik z listą Maców i adresami IPv4 Tailscale."
        }
    }

    private func setRemember(_ enabled: Bool) {
        if !enabled && credentials.hasSavedPassword && !credentials.forget(for: key) { return }
        rememberPassword = enabled
    }

    private func connect() {
        guard canConnect, let mac = selected else { return }
        let requestedKey = key
        focus = nil
        probe.reset()
        Task {
            guard let password = await credentials.resolve(for: requestedKey),
                  requestedKey == key, !session.showsRemoteScreen else { return }
            savedMacs.remember(hostname: requestedKey.hostname, username: requestedKey.username)
            session.connect(hostname: requestedKey.hostname, port: requestedKey.port,
                            username: requestedKey.username, password: password,
                            rememberPassword: rememberPassword, name: mac.name)
            if session.showsRemoteScreen { credentials.clearEntry() }
        }
    }
}
