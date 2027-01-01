import SwiftUI

/// Database na khulle: data mucha ba crash na kore user-ke janano.
public struct StoreErrorView: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView {
            Label {
                Text("Your data could not be opened", bundle: .module)
            } icon: {
                Image(systemName: "exclamationmark.triangle")
            }
        } description: {
            Text("Restart your phone and open Pillora again. Do not delete the app, or your data will be lost.", bundle: .module)
        }
    }
}
