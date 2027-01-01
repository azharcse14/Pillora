import DesignSystem
import SwiftUI

public struct RootView: View {
    public init() {}

    public var body: some View {
        TabView {
            tab("Today", icon: "checklist", empty: "No doses today")
            tab("Medications", icon: "pills", empty: "No medications yet")
            tab("History", icon: "calendar", empty: "No history yet")
            tab("Settings", icon: "gearshape", empty: "No settings yet")
        }
        .tint(.brand)
    }

    private func tab(
        _ title: LocalizedStringKey, icon: String, empty: LocalizedStringKey
    ) -> some TabContent<Never> {
        Tab {
            NavigationStack {
                ContentUnavailableView {
                    Label { Text(empty, bundle: .module) } icon: { Image(systemName: icon) }
                }
                .navigationTitle(Text(title, bundle: .module))
            }
        } label: {
            Label { Text(title, bundle: .module) } icon: { Image(systemName: icon) }
        }
    }
}

#Preview {
    RootView()
}
