import Foundation

public enum MediaKey: Int, Codable, CaseIterable {
    case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3
    case mute = 7, playPause = 16, next = 17, previous = 18
    /// Luz do teclado (NX_KEYTYPE_ILLUMINATION_UP/DOWN).
    case keyboardLightUp = 21, keyboardLightDown = 22
}

/// O que um gesto faz.
public enum Action: Codable, Equatable {
    /// Atalho de teclado. `flags` são os modificadores (valor de `CGEventFlags`).
    case keys(code: UInt16, flags: UInt64, label: String)
    case media(MediaKey, label: String)
    case app(path: String, name: String)

    public var title: String {
        switch self {
        case .keys(_, _, let label), .media(_, let label): return label
        case .app(_, let name): return name
        }
    }
}
