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
                    TextField("Name, e.g. MacBook Pro", text: $mac.name)
                        .accessibilityIdentifier("mac-name")
                    TextField("Tailscale IPv4 address", text: $mac.hostname)
                        .accessibilityIdentifier("mac-address")
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(editing)
                    TextField("Mac username", text: $mac.username)
                        .accessibilityIdentifier("mac-user")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: { Text("Mac") } footer: {
                    Text(editing ? "To use a different address, add a new Mac. Each saved password belongs to one address and username."
                                : Tailnet.addressHint)
                }
                Section("On your Mac") {
                    Text("Open System Settings → General → Sharing and turn on Screen Sharing for your account.")
                    Text("Run whoami in Terminal to find your Mac username.")
                }
            }
            .navigationTitle(editing ? "Edit Mac" : "Add a Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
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
                Section("Your first connection") {
                    step("1.circle.fill", "Connect to Tailscale", "Connect both devices to the same Tailscale network. In the Tailscale app, copy your Mac’s IPv4 address from the device list.")
                    step("2.circle.fill", "Turn on Screen Sharing", "On your Mac, open System Settings → General → Sharing. Turn on Screen Sharing and click ⓘ next to it. Select “Only these users” and add your account. Leave the separate VNC password off.")
                    step("3.circle.fill", "Sign in to your Mac", "Run whoami in Terminal on your Mac. Use that username and your Mac login password. You can save the password in Keychain on this device.")
                }
                Section("Controls") { GestureHelp() }
                Section("Troubleshooting") {
                    Text("Tap Check Connection. Make sure your Mac is awake, Tailscale is connected on both devices, and your network allows TCP port 5900.")
                    Text("Screen Sharing may also be reachable over local Wi-Fi. Do not forward port 5900 on your router.")
                    Text("Anyone near your Mac can see what you do. Switching away from Pulpit disconnects the session and leaves the Mac unlocked.")
                }
            }
            .navigationTitle("Help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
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
        Label("In Direct Touch mode, tap where you want to click.", systemImage: "hand.tap")
        Label("In Trackpad mode, drag a finger to move the pointer. Tap anywhere to click.", systemImage: "rectangle.and.hand.point.up.left")
        Label("Touch and hold, then move your finger to drag an item.", systemImage: "hand.draw")
        Label("Tap with two fingers to right-click.", systemImage: "hand.tap")
        Label("Drag with two fingers to scroll. When zoomed in, this gesture pans the desktop.", systemImage: "arrow.up.and.down")
        Label("Spread two fingers to zoom in. Tap Fit to Screen to see the entire desktop.", systemImage: "arrow.up.left.and.arrow.down.right")
        Label("In portrait, use the lower trackpad to keep the screen in view. You can turn it off in Desktop Options.", systemImage: "ipad")
        Label("Tap the keyboard icon to type. Open the ⌘ menu to send shortcuts that iPadOS handles locally.", systemImage: "keyboard")
    }
}
