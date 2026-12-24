import SwiftUI

struct MacEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var mac: SavedMac
    let editing: Bool
    let save: (SavedMac) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nazwa, np. MacBook Pro", text: $mac.name)
                        .accessibilityIdentifier("mac-name")
                    TextField("Adres IPv4 z Tailscale", text: $mac.hostname)
                        .accessibilityIdentifier("mac-address")
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(editing)
                    TextField("Użytkownik Maca", text: $mac.username)
                        .accessibilityIdentifier("mac-user")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: { Text("Komputer") } footer: {
                    Text(editing ? "Aby użyć innego adresu, dodaj nowy profil. Hasło jest przypisane do adresu i użytkownika."
                                : Tailnet.addressHint)
                }
                Section("Na Macu") {
                    Text("W Ustawieniach systemowych wybierz Ogólne → Udostępnianie i włącz Udostępnianie ekranu dla swojego konta.")
                    Text("Krótką nazwę użytkownika wyświetlisz w Terminalu poleceniem whoami.")
                }
            }
            .navigationTitle(editing ? "Edytuj profil" : "Dodaj Maca")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        mac.hostname = SavedMac.normalize(mac.hostname)
                        mac.username = mac.username.trimmingCharacters(in: .whitespacesAndNewlines)
                        mac.name = mac.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if mac.name.isEmpty { mac.name = mac.hostname }
                        save(mac)
                        dismiss()
                    }
                    .accessibilityIdentifier("save-mac")
                    .disabled(Tailnet.address(mac.hostname) == nil || mac.name.count > 128 || mac.username.utf8.count > 63)
                }
            }
        }
        .tint(AppTheme.accent)
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Pierwsze połączenie") {
                    step("1.circle.fill", "Włącz Tailscale", "Połącz Maca i iPada z tą samą siecią Tailscale. Wybierz na iPadzie adres IPv4 Maca z listy urządzeń.")
                    step("2.circle.fill", "Włącz Udostępnianie ekranu", "Na Macu otwórz Ustawienia systemowe → Ogólne → Udostępnianie. Kliknij ⓘ obok Udostępniania ekranu. Wybierz „Tylko ci użytkownicy” i dodaj swoje konto. Zostaw wyłączone osobne hasło VNC.")
                    step("3.circle.fill", "Zaloguj się do Maca", "Użyj krótkiej nazwy konta z polecenia whoami i hasła odblokowującego Maca. Opcjonalnie zapisz hasło w pęku kluczy tego urządzenia.")
                }
                Section("Sterowanie") { GestureHelp() }
                Section("Gdy połączenie nie działa") {
                    Text("Kliknij „Sprawdź połączenie”. Sprawdź zasilanie i stan uśpienia Maca, Tailscale na obu urządzeniach oraz dostęp do TCP 5900 w sieci Tailscale.")
                    Text("Włączenie Udostępniania ekranu może też udostępnić usługę w lokalnym Wi-Fi. Nie przekierowuj portu 5900 na routerze.")
                    Text("Osoby przy Macu mogą widzieć Twoje działania. Przejście aplikacji w tło kończy połączenie, ale nie blokuje Maca.")
                }
            }
            .navigationTitle("Pomoc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() } }
            }
        }
        .tint(AppTheme.accent)
    }

    private func step(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(AppTheme.accent)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 6)
    }
}

struct GestureHelp: View {
    var body: some View {
        Label("Dotyk — stuknij w wybrane miejsce, aby kliknąć.", systemImage: "hand.tap")
        Label("Gładzik — przesuń palec, aby poruszyć kursorem. Stuknij w dowolnym miejscu, aby kliknąć.", systemImage: "rectangle.and.hand.point.up.left")
        Label("Przytrzymaj, a następnie przesuń palec, aby przeciągnąć element.", systemImage: "hand.draw")
        Label("Stuknij dwoma palcami, aby kliknąć prawym przyciskiem.", systemImage: "hand.tap")
        Label("Przesuwaj dwa palce, aby przewijać. Po powiększeniu ten gest przesuwa widok.", systemImage: "arrow.up.and.down")
        Label("Rozsuń palce, aby powiększyć pulpit. Użyj przycisku dopasowania, aby wrócić do całego obrazu.", systemImage: "arrow.up.left.and.arrow.down.right")
        Label("W pionie użyj dolnego gładzika, aby palcem nie zasłaniać obrazu. Możesz go wyłączyć w opcjach pulpitu.", systemImage: "ipad")
        Label("Włącz klawiaturę ekranową na pasku. Skróty przechwytywane przez iPadOS znajdziesz w menu ⌘.", systemImage: "keyboard")
    }
}
