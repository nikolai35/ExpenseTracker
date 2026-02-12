import Foundation

enum ExpenseCategory: String, CaseIterable, Codable, Identifiable {
    case base, life, love, hobbies, extras

    var id: String { rawValue }

    var label: String {
        rawValue.capitalized
    }
}

struct CurrencyDef: Identifiable, Hashable {
    let code: String
    let symbol: String
    let decimals: Int

    var id: String { code }
}

let supportedCurrencies: [CurrencyDef] = [
    CurrencyDef(code: "USD", symbol: "$", decimals: 2),
    CurrencyDef(code: "EUR", symbol: "\u{20AC}", decimals: 2),
    CurrencyDef(code: "CAD", symbol: "CA$", decimals: 2),
    CurrencyDef(code: "VND", symbol: "\u{20AB}", decimals: 0),
    CurrencyDef(code: "THB", symbol: "\u{0E3F}", decimals: 2),
]

private func formatter(decimals: Int) -> NumberFormatter {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    f.minimumFractionDigits = decimals
    f.maximumFractionDigits = decimals
    f.groupingSeparator = ","
    f.decimalSeparator = "."
    f.usesGroupingSeparator = true
    return f
}

struct Expense: Identifiable, Codable {
    let id: UUID
    var amount: Double
    var currencyCode: String
    var amountUSD: Double
    var category: ExpenseCategory
    let date: Date
    var note: String

    var currencyDef: CurrencyDef? {
        supportedCurrencies.first { $0.code == currencyCode }
    }

    var formattedOriginal: String {
        let def = currencyDef
        let decimals = def?.decimals ?? 2
        let symbol = def?.symbol ?? currencyCode
        let fmt = formatter(decimals: decimals)
        let numStr = fmt.string(from: NSNumber(value: amount)) ?? String(format: "%.\(decimals)f", amount)
        return "\(symbol)\(numStr) \(currencyCode)"
    }

    var formattedUSD: String {
        let fmt = formatter(decimals: 2)
        let numStr = fmt.string(from: NSNumber(value: amountUSD)) ?? String(format: "%.2f", amountUSD)
        return "$\(numStr)"
    }
}
