import Foundation

/// App UI language. Mirrors the `@AppStorage("appLanguage")` value ("en" / "pt-BR").
enum AppLanguage: String, CaseIterable, Hashable {
    case en
    case ptBR = "pt-BR"

    var localeIdentifier: String { rawValue }

    init(storedValue: String) {
        self = storedValue == "pt-BR" ? .ptBR : .en
    }
}
