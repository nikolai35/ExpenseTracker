import Foundation
import SwiftUI

class ExpenseStore: ObservableObject {
    @Published var expenses: [Expense] = []
    @Published var rates: [String: Double] = ["USD": 1.0]
    @Published var ratesLastUpdated: Date?
    @Published var rateStatus: String = "Loading rates..."

    @AppStorage("lastCurrencyCode") var lastCurrencyCode: String = "USD"

    private let saveKey = "saved_expenses"
    private let ratesCacheKey = "cached_rates"
    private let ratesCacheDateKey = "cached_rates_date"

    init() {
        load()
        loadCachedRates()
        fetchRates()
    }

    // MARK: - Exchange Rates

    func fetchRates() {
        rateStatus = "Updating rates..."

        guard let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self = self else { return }

                if error != nil {
                    self.rateStatus = "Offline \u{2013} using cached rates"
                    return
                }

                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let allRates = json["rates"] as? [String: Double] else {
                    self.rateStatus = "Failed to parse rates"
                    return
                }

                var filtered: [String: Double] = ["USD": 1.0]
                for currency in supportedCurrencies {
                    if let rate = allRates[currency.code] {
                        filtered[currency.code] = 1.0 / rate
                    }
                }

                self.rates = filtered
                self.ratesLastUpdated = Date()
                self.rateStatus = "Rates updated"
                self.cacheRates(filtered)
            }
        }.resume()
    }

    func rateToUSD(for code: String) -> Double {
        rates[code] ?? 1.0
    }

    private func cacheRates(_ rates: [String: Double]) {
        UserDefaults.standard.set(rates, forKey: ratesCacheKey)
        UserDefaults.standard.set(Date(), forKey: ratesCacheDateKey)
    }

    private func loadCachedRates() {
        if let cached = UserDefaults.standard.dictionary(forKey: ratesCacheKey) as? [String: Double] {
            rates = cached
            rateStatus = "Using cached rates"
        }
        if let date = UserDefaults.standard.object(forKey: ratesCacheDateKey) as? Date {
            ratesLastUpdated = date
        }
    }

    // MARK: - Add / Edit / Delete

    func add(amount: Double, currencyCode: String, category: ExpenseCategory, note: String) {
        let rate = rateToUSD(for: currencyCode)
        let usd = amount * rate

        let expense = Expense(
            id: UUID(),
            amount: amount,
            currencyCode: currencyCode,
            amountUSD: usd,
            category: category,
            date: Date(),
            note: note
        )

        expenses.insert(expense, at: 0)
        lastCurrencyCode = currencyCode
        save()
    }

    func update(_ expense: Expense, amount: Double, currencyCode: String, category: ExpenseCategory, note: String) {
        guard let idx = expenses.firstIndex(where: { $0.id == expense.id }) else { return }
        let rate = rateToUSD(for: currencyCode)
        expenses[idx].amount = amount
        expenses[idx].currencyCode = currencyCode
        expenses[idx].amountUSD = amount * rate
        expenses[idx].category = category
        expenses[idx].note = note
        save()
    }

    func delete(_ expense: Expense) {
        expenses.removeAll { $0.id == expense.id }
        save()
    }

    // MARK: - Totals

    func totalUSD(for date: Date) -> Double {
        let cal = Calendar.current
        return expenses
            .filter { cal.isDate($0.date, inSameDayAs: date) }
            .reduce(0) { $0 + $1.amountUSD }
    }

    func monthlyTotalUSD(year: Int, month: Int) -> Double {
        let cal = Calendar.current
        return expenses.filter {
            let comps = cal.dateComponents([.year, .month], from: $0.date)
            return comps.year == year && comps.month == month
        }.reduce(0) { $0 + $1.amountUSD }
    }

    func expensesForToday() -> [Expense] {
        let cal = Calendar.current
        return expenses.filter { cal.isDateInToday($0.date) }
    }

    func expensesForMonth(year: Int, month: Int) -> [Expense] {
        let cal = Calendar.current
        return expenses.filter {
            let comps = cal.dateComponents([.year, .month], from: $0.date)
            return comps.year == year && comps.month == month
        }
    }

    // MARK: - Grouped by day

    func expensesGroupedByDay(_ list: [Expense]) -> [(date: Date, expenses: [Expense])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: list) { expense in
            cal.startOfDay(for: expense.date)
        }
        return grouped.sorted { $0.key > $1.key }
            .map { (date: $0.key, expenses: $0.value) }
    }

    // MARK: - Persistence

    private func save() {
        if let data = try? JSONEncoder().encode(expenses) {
            UserDefaults.standard.set(data, forKey: saveKey)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: saveKey),
              let decoded = try? JSONDecoder().decode([Expense].self, from: data) else { return }
        expenses = decoded
    }
}
