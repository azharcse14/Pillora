import DesignSystem
import SwiftUI

public struct RootView: View {
    @AppStorage("onboarding.done") private var onboardingDone = false

    public init() {}

    public var body: some View {
        TabView {
            Tab(loc("Today"), systemImage: "checklist") { TodayView() }
            Tab(loc("Medications"), systemImage: "pills") { MedicationsView() }
            Tab(loc("History"), systemImage: "calendar") {
                NavigationStack {
                    ContentUnavailableView(loc("No history yet"), systemImage: "calendar")
                        .navigationTitle(loc("History"))
                }
            }
            Tab(loc("Settings"), systemImage: "gearshape") { SettingsView() }
        }
        .tint(.brand)
        .fullScreenCover(isPresented: Binding(get: { !onboardingDone }, set: { onboardingDone = !$0 })) {
            OnboardingView { onboardingDone = true }
                .tint(.brand)
        }
    }
}
