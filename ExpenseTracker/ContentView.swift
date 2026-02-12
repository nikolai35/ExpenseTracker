import SwiftUI

// MARK: - Thousand-separator input formatter

class ThousandSeparatorFormatter: ObservableObject {
    @Published var text: String = ""
    @Published var rawValue: Double?
    private var isUpdating = false

    private let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 2
        return f
    }()

    func update(_ newText: String) {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }

        // Strip commas to get the raw numeric string
        let cleaned = newText.replacingOccurrences(of: ",", with: "")

        // Filter to only valid characters
        let allowed = cleaned.filter { $0.isNumber || $0 == "." }
        guard !allowed.isEmpty else {
            text = ""
            rawValue = nil
            return
        }

        // While user is still typing decimals, don't reformat the decimal part
        if allowed.contains(".") {
            let parts = allowed.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
            let intStr = String(parts[0])
            let decStr = parts.count > 1 ? String(parts[1]) : ""

            // Format only the integer part with thousand separators
            if let intVal = Int(intStr) {
                let fmtInt = NumberFormatter()
                fmtInt.numberStyle = .decimal
                fmtInt.locale = Locale(identifier: "en_US")
                fmtInt.groupingSeparator = ","
                fmtInt.usesGroupingSeparator = true
                fmtInt.maximumFractionDigits = 0
                let formattedInt = fmtInt.string(from: NSNumber(value: intVal)) ?? intStr
                text = formattedInt + "." + decStr
            } else if intStr.isEmpty {
                text = "0." + decStr
            }
            rawValue = Double(allowed)
        } else {
            // No decimal point — format the whole number
            if let value = Double(allowed) {
                rawValue = value
                formatter.minimumFractionDigits = 0
                formatter.maximumFractionDigits = 0
                text = formatter.string(from: NSNumber(value: value)) ?? allowed
            }
        }
    }

    func clear() {
        text = ""
        rawValue = nil
    }
}

// MARK: - Main View

struct ContentView: View {
    @StateObject private var store = ExpenseStore()
    @StateObject private var amountFormatter = ThousandSeparatorFormatter()

    @State private var selectedCurrency = "USD"
    @State private var selectedCategory: ExpenseCategory = .base
    @State private var note = ""
    @State private var viewMode: ViewMode = .daily
    @State private var editingExpense: Expense?

    enum ViewMode: String, CaseIterable {
        case daily = "Today"
        case monthly = "This Month"
    }

    var body: some View {
        VStack(spacing: 0) {
            inputSection
            Divider()
            summarySection
            Divider()
            expenseList
            Divider()
            rateStatusBar
        }
        .frame(minWidth: 500, minHeight: 560)
        .onAppear {
            selectedCurrency = store.lastCurrencyCode
        }
        .sheet(item: $editingExpense) { expense in
            EditExpenseView(store: store, expense: expense) {
                editingExpense = nil
            }
        }
    }

    // MARK: - Input

    private var inputSection: some View {
        VStack(spacing: 10) {
            Text("Add Expense")
                .font(.headline)

            HStack(spacing: 8) {
                TextField("Amount", text: $amountFormatter.text)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 120)
                    .onChange(of: amountFormatter.text) { newVal in
                        amountFormatter.update(newVal)
                    }

                Picker("", selection: $selectedCurrency) {
                    ForEach(supportedCurrencies) { c in
                        Text(c.code).tag(c.code)
                    }
                }
                .frame(width: 90)

                Picker("", selection: $selectedCategory) {
                    ForEach(ExpenseCategory.allCases) { cat in
                        Text(cat.label).tag(cat)
                    }
                }
                .frame(width: 110)

                TextField("Note (optional)", text: $note)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 80)

                Button("Add") {
                    addExpense()
                }
                .disabled(amountFormatter.rawValue == nil)
                .keyboardShortcut(.return, modifiers: [])
            }
        }
        .padding()
    }

    // MARK: - Summary

    private var summarySection: some View {
        VStack(spacing: 8) {
            Picker("", selection: $viewMode) {
                ForEach(ViewMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)

            let total = currentTotal
            Text("Total: \(formattedTotal(total)) USD")
                .font(.title2.bold())
                .foregroundColor(total > 0 ? .primary : .secondary)
        }
        .padding(.vertical, 10)
    }

    private func formattedTotal(_ value: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        f.usesGroupingSeparator = true
        return "$" + (f.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value))
    }

    private var currentTotal: Double {
        let now = Date()
        let cal = Calendar.current
        switch viewMode {
        case .daily:
            return store.totalUSD(for: now)
        case .monthly:
            let comps = cal.dateComponents([.year, .month], from: now)
            return store.monthlyTotalUSD(year: comps.year!, month: comps.month!)
        }
    }

    // MARK: - Expense List

    private var expenseList: some View {
        let items = currentExpenses
        let groups = store.expensesGroupedByDay(items)
        return Group {
            if items.isEmpty {
                Spacer()
                Text("No expenses yet")
                    .foregroundColor(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(groups, id: \.date) { group in
                        Section(header: Text(daySectionTitle(group.date))
                            .font(.subheadline.bold())
                            .foregroundColor(.secondary)
                        ) {
                            ForEach(group.expenses) { expense in
                                ExpenseRow(expense: expense)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            store.delete(expense)
                                        } label: {
                                            Label("Delete", systemImage: "trash.fill")
                                        }
                                    }
                                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                        Button {
                                            editingExpense = expense
                                        } label: {
                                            Label("Edit", systemImage: "pencil")
                                        }
                                        .tint(.blue)
                                    }
                            }
                        }
                    }
                }
            }
        }
    }

    private func daySectionTitle(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) {
            return "Today"
        } else if cal.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            let fmt = DateFormatter()
            fmt.dateFormat = "EEEE, MMM d"
            return fmt.string(from: date)
        }
    }

    private var currentExpenses: [Expense] {
        let now = Date()
        let cal = Calendar.current
        switch viewMode {
        case .daily:
            return store.expensesForToday()
        case .monthly:
            let comps = cal.dateComponents([.year, .month], from: now)
            return store.expensesForMonth(year: comps.year!, month: comps.month!)
        }
    }

    // MARK: - Rate Status

    private var rateStatusBar: some View {
        HStack {
            Text(store.rateStatus)
                .font(.caption)
                .foregroundColor(.secondary)

            if let date = store.ratesLastUpdated {
                Text("(\(date, formatter: Self.timeFmt))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button("Refresh") {
                store.fetchRates()
            }
            .font(.caption)
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, HH:mm"
        return f
    }()

    // MARK: - Actions

    private func addExpense() {
        guard let amount = amountFormatter.rawValue, amount > 0 else { return }
        store.add(amount: amount, currencyCode: selectedCurrency, category: selectedCategory, note: note)
        amountFormatter.clear()
        note = ""
    }
}

// MARK: - Edit Sheet

struct EditExpenseView: View {
    @ObservedObject var store: ExpenseStore
    let expense: Expense
    let onDismiss: () -> Void

    @StateObject private var amountFormatter = ThousandSeparatorFormatter()
    @State private var selectedCurrency: String = "USD"
    @State private var selectedCategory: ExpenseCategory = .base
    @State private var note: String = ""

    var body: some View {
        VStack(spacing: 16) {
            Text("Edit Expense")
                .font(.headline)

            HStack(spacing: 8) {
                TextField("Amount", text: $amountFormatter.text)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 120)
                    .onChange(of: amountFormatter.text) { newVal in
                        amountFormatter.update(newVal)
                    }

                Picker("", selection: $selectedCurrency) {
                    ForEach(supportedCurrencies) { c in
                        Text(c.code).tag(c.code)
                    }
                }
                .frame(width: 90)

                Picker("", selection: $selectedCategory) {
                    ForEach(ExpenseCategory.allCases) { cat in
                        Text(cat.label).tag(cat)
                    }
                }
                .frame(width: 110)
            }

            TextField("Note (optional)", text: $note)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("Cancel") {
                    onDismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Save") {
                    guard let amount = amountFormatter.rawValue, amount > 0 else { return }
                    store.update(expense, amount: amount, currencyCode: selectedCurrency, category: selectedCategory, note: note)
                    onDismiss()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(amountFormatter.rawValue == nil)
            }
        }
        .padding(20)
        .frame(width: 400)
        .onAppear {
            amountFormatter.update(String(expense.amount))
            selectedCurrency = expense.currencyCode
            selectedCategory = expense.category
            note = expense.note
        }
    }
}

// MARK: - Expense Row

struct ExpenseRow: View {
    let expense: Expense

    private var timeString: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: expense.date)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(expense.category.label)
                        .font(.callout.bold())
                    if !expense.note.isEmpty {
                        Text("- \(expense.note)")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                Text(timeString)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(expense.formattedOriginal)
                    .font(.body.monospacedDigit())
                if expense.currencyCode != "USD" {
                    Text(expense.formattedUSD)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
