import Reminders
import SwiftUI

struct SettingsView: View {
    @Environment(MedicationService.self) private var service
    @Environment(\.openURL) private var openURL
    @AppStorage(ReminderDefaults.showNames) private var showNames = false
    @AppStorage(ReminderDefaults.followUps) private var followUps = true
    @State private var confirmDelete = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(loc("Show medicine names"), isOn: $showNames)
                } footer: {
                    Text(loc("When on, anyone who can see your lock screen can read your medicine names."))
                }

                Section {
                    Toggle(loc("Follow-up reminder"), isOn: $followUps)
                } footer: {
                    Text(loc("If you do not respond, you are reminded once more after 15 minutes."))
                }

                Section(loc("Notification permission")) {
                    switch service.authorization {
                    case .allowed:
                        Label(loc("Allowed"), systemImage: "checkmark.circle.fill")
                        settingsButton
                    case .denied:
                        Label(loc("Off"), systemImage: "bell.slash.fill")
                        settingsButton
                    case .notDetermined:
                        Label(loc("Not asked yet"), systemImage: "questionmark.circle")
                        Button(loc("Allow reminders")) {
                            Task { await service.requestAuthorization() }
                        }
                        .frame(minHeight: 44)
                    }
                }

                Section(loc("Medical disclaimer")) {
                    Text(loc("Pillora does not give medical advice. Reminders can fail or arrive late, so do not rely on this app as your only safeguard."))
                }

                Section {
                    Button(loc("Delete all data"), role: .destructive) { confirmDelete = true }
                        .frame(minHeight: 44)
                        .confirmationDialog(
                            loc("Do you want to delete all data?"), isPresented: $confirmDelete, titleVisibility: .visible
                        ) {
                            Button(loc("Delete all data"), role: .destructive, action: deleteAll)
                            Button(loc("Cancel"), role: .cancel) {}
                        } message: {
                            Text(loc("All medicines, schedules and history will be removed. This cannot be undone."))
                        }
                }
            }
            .navigationTitle(loc("Settings"))
        }
        .onChange(of: showNames) { Task { await service.refresh() } }
        .onChange(of: followUps) { Task { await service.refresh() } }
        .saveErrorAlert($failed)
    }

    private var settingsButton: some View {
        Button(loc("Open notification settings")) {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
        }
        .frame(minHeight: 44)
    }

    private func deleteAll() {
        Task {
            do { try await service.deleteEverything() } catch { failed = true }
        }
    }
}
