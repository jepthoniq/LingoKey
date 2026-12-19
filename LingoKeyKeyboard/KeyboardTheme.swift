import UIKit

/// Adaptive light/dark colors for the keyboard. Dynamic UIColor providers mean
/// the keyboard follows the system appearance without re-rendering on every
/// trait change.
enum KeyboardTheme {
    static let background = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.10, green: 0.105, blue: 0.115, alpha: 1)
            : UIColor(red: 0.80, green: 0.82, blue: 0.86, alpha: 1)
    }

    static let toolbarBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.10, green: 0.105, blue: 0.115, alpha: 1)
            : UIColor(red: 0.80, green: 0.82, blue: 0.86, alpha: 1)
    }

    static let keyBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.26, green: 0.265, blue: 0.28, alpha: 1)
            : UIColor.white
    }

    static let keyPressed = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.38, green: 0.39, blue: 0.41, alpha: 1)
            : UIColor(red: 0.70, green: 0.72, blue: 0.76, alpha: 1)
    }

    static let specialKeyBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.16, green: 0.165, blue: 0.18, alpha: 1)
            : UIColor(red: 0.66, green: 0.69, blue: 0.74, alpha: 1)
    }

    static let specialKeyPressed = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.30, green: 0.31, blue: 0.33, alpha: 1)
            : UIColor(red: 0.58, green: 0.61, blue: 0.66, alpha: 1)
    }

    static let keyText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white
            : UIColor(white: 0.07, alpha: 1)
    }

    static let secondaryText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.72, alpha: 1)
            : UIColor(white: 0.34, alpha: 1)
    }

    static let accent = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.24, green: 0.78, blue: 0.70, alpha: 1)
            : UIColor(red: 0.04, green: 0.44, blue: 0.39, alpha: 1)
    }

    /// Bright green used by the primary Translate action, close to the iOS
    /// keyboard apps the visual design follows.
    static let translateGreen = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.32, green: 0.80, blue: 0.44, alpha: 1)
            : UIColor(red: 0.13, green: 0.63, blue: 0.29, alpha: 1)
    }

    static let accentPressed = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.16, green: 0.60, blue: 0.54, alpha: 1)
            : UIColor(red: 0.02, green: 0.30, blue: 0.27, alpha: 1)
    }

    static let accentText = UIColor.white

    static let panelBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.145, green: 0.15, blue: 0.165, alpha: 1)
            : UIColor(red: 0.93, green: 0.94, blue: 0.96, alpha: 1)
    }

    static let panelFieldBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.21, green: 0.215, blue: 0.23, alpha: 1)
            : UIColor.white
    }

    static let bannerBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.09, green: 0.22, blue: 0.21, alpha: 1)
            : UIColor(red: 0.86, green: 0.95, blue: 0.93, alpha: 1)
    }

    static let errorText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.67, blue: 0.36, alpha: 1)
            : UIColor(red: 0.65, green: 0.30, blue: 0.04, alpha: 1)
    }

    static let warningText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.78, blue: 0.42, alpha: 1)
            : UIColor(red: 0.58, green: 0.34, blue: 0.02, alpha: 1)
    }

    static let experimentalText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.80, green: 0.68, blue: 1.0, alpha: 1)
            : UIColor(red: 0.40, green: 0.22, blue: 0.68, alpha: 1)
    }

    static let successText = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.48, green: 0.86, blue: 0.62, alpha: 1)
            : UIColor(red: 0.10, green: 0.48, blue: 0.24, alpha: 1)
    }

    static let separator = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.09)
            : UIColor(white: 0.0, alpha: 0.10)
    }

    /// Dark keyboard-height surface for the language picker overlay.
    static let pickerBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.17, green: 0.17, blue: 0.18, alpha: 1)
            : UIColor(red: 0.93, green: 0.94, blue: 0.96, alpha: 1)
    }

    /// Center-row highlight behind the selected language in the wheel picker.
    static let pickerRowHighlight = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.06)
            : UIColor(white: 0.0, alpha: 0.07)
    }

    /// Circular checkmark, swap button, and the globe badge behind "auto".
    static let pickerControlBackground = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.25)
            : UIColor(white: 0.0, alpha: 0.08)
    }
}

/// Layout constants shared by the view hierarchy and the view controller's
/// adaptive height constraint. The keyboard grows only when the clipboard
/// suggestion banner or the translation panel is visible.
enum KeyboardMetrics {
    static let toolbarHeight: CGFloat = 40
    static let bannerHeight: CGFloat = 52
    static let panelHeight: CGFloat = 112
    static let rowSpacing: CGFloat = 6
    static let keySpacing: CGFloat = 5
    static let horizontalInset: CGFloat = 4
    static let keysVerticalPadding: CGFloat = 6

    static func baseHeight(forWidth width: CGFloat) -> CGFloat {
        if width >= 600 { return 270 }
        if width < 340 { return 234 }
        return 244
    }

    /// Total height of the extension's root view, including the bottom safe
    /// area inset. Clamped so the keyboard never takes an unreasonable share of
    /// the screen on small or landscape devices.
    static func totalHeight(width: CGFloat, bottomInset: CGFloat, showsBanner: Bool, showsPanel: Bool) -> CGFloat {
        let extras = (showsBanner ? bannerHeight : 0) + (showsPanel ? panelHeight : 0)
        let inset = max(bottomInset, 0)
        return min(max(baseHeight(forWidth: width) + extras + inset, 210), 430)
    }
}
