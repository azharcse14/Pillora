import DesignSystem
import Reminders
import SwiftUI

struct OnboardingView: View {
    @Environment(MedicationService.self) private var service
    let finish: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "pills.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color.brand)
                    .accessibilityHidden(true)
                Text(loc("Welcome to Pillora"))
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(loc("Add your medicines and times. Pillora reminds you and keeps a record of what you took or skipped."))
                Label {
                    Text(loc("Pillora does not give medical advice. Reminders can fail or arrive late, so do not rely on this app as your only safeguard."))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .multilineTextAlignment(.leading)
                .padding()
                .background(.quaternary, in: .rect(cornerRadius: 16))
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button {
                    Task {
                        await service.requestAuthorization()
                        finish()
                    }
                } label: {
                    Text(loc("Allow reminders")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button {
                    finish()
                } label: {
                    Text(loc("Not now")).frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .controlSize(.large)
            .padding()
            .background(.background)
        }
    }
}
