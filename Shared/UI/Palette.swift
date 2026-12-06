import UIKit

enum Palette {
    static let forest = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.561, green: 0.749, blue: 0.620, alpha: 1)
            : UIColor(red: 0.118, green: 0.302, blue: 0.227, alpha: 1)
    }

    static let copper = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.878, green: 0.627, blue: 0.478, alpha: 1)
            : UIColor(red: 0.722, green: 0.380, blue: 0.227, alpha: 1)
    }

    static let background = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.078, green: 0.075, blue: 0.067, alpha: 1)
            : UIColor(red: 0.953, green: 0.937, blue: 0.906, alpha: 1)
    }

    static let card = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.129, green: 0.122, blue: 0.110, alpha: 1)
            : UIColor(red: 0.996, green: 0.988, blue: 0.973, alpha: 1)
    }

    static let ink = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.957, green: 0.937, blue: 0.902, alpha: 1)
            : UIColor(red: 0.110, green: 0.098, blue: 0.082, alpha: 1)
    }

    static let muted = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.639, green: 0.604, blue: 0.565, alpha: 1)
            : UIColor(red: 0.435, green: 0.404, blue: 0.369, alpha: 1)
    }

    static let line = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.227, green: 0.204, blue: 0.173, alpha: 1)
            : UIColor(red: 0.894, green: 0.867, blue: 0.824, alpha: 1)
    }

    static let danger = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.910, green: 0.420, blue: 0.365, alpha: 1)
            : UIColor(red: 0.655, green: 0.220, blue: 0.180, alpha: 1)
    }

    static func tint(for category: ClipCategory) -> UIColor {
        switch category {
        case .text: return ink
        case .link: return forest
        case .phone: return copper
        case .email: return UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.55, green: 0.67, blue: 0.78, alpha: 1)
                : UIColor(red: 0.24, green: 0.38, blue: 0.48, alpha: 1)
        }
        case .address: return UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.72, green: 0.68, blue: 0.42, alpha: 1)
                : UIColor(red: 0.42, green: 0.40, blue: 0.18, alpha: 1)
        }
        case .code: return copper
        case .image: return forest
        }
    }
}
