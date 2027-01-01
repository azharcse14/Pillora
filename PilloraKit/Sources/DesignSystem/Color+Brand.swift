import SwiftUI

extension Color {
    /// Light ar dark duitatei background-er upor text hishebe pora jay.
    public static let brand = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.18, green: 0.83, blue: 0.75, alpha: 1)
            : UIColor(red: 0.06, green: 0.46, blue: 0.43, alpha: 1)
    })
}
