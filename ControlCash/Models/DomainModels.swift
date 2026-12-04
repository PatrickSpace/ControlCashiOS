import SwiftUI
import FirebaseFirestore

struct TransactionEditorContext: Identifiable {
    let id: String
    let isNew: Bool
    let transaction: Transaction

    static func create(accounts: [Account], cards: [CreditCard], categories: [Category]) -> TransactionEditorContext {
        let activeExpenseCategory = categories.first { $0.isActive && $0.type == .expense }
        let activeAccount = accounts.first { $0.isActive }

        return TransactionEditorContext(
            id: UUID().uuidString,
            isNew: true,
            transaction: Transaction(
                id: UUID().uuidString,
                type: .expense,
                amount: 0,
                date: DateFormatter.controlCashDate.string(from: Date()),
                description: nil,
                categoryId: activeExpenseCategory?.id,
                accountId: activeAccount?.id,
                destinationAccountId: nil,
                cardId: nil,
                paymentMethod: .debit
            )
        )
    }

    static func edit(_ transaction: Transaction) -> TransactionEditorContext {
        TransactionEditorContext(id: transaction.id, isNew: false, transaction: transaction)
    }
}

struct RecommendedCard {
    let card: CreditCard
    let available: Double
    let usage: Double
}

struct Budget: Identifiable {
    let id: String
    let name: String
    let categoryId: String
    let period: String
    let limitAmount: Double
    let updatedAt: Date
    let isActive: Bool

    init?(id: String, data: [String: Any]) {
        guard
            let name = data["name"] as? String,
            let categoryId = data["categoryId"] as? String,
            let limitAmount = Transaction.amountValue(from: data["limitAmount"])
        else {
            return nil
        }

        self.id = id
        self.name = name
        self.categoryId = categoryId
        self.period = data["period"] as? String ?? "monthly"
        self.limitAmount = limitAmount
        self.updatedAt = (data["updatedAt"] as? Timestamp)?.dateValue()
            ?? (data["createdAt"] as? Timestamp)?.dateValue() ?? .distantPast
        self.isActive = data["isActive"] as? Bool ?? true
    }
}

struct Account: Identifiable {
    let id: String
    let name: String
    let type: AccountType
    let classification: AccountClassification
    let cardId: String?
    let isActive: Bool

    init?(id: String, data: [String: Any]) {
        guard let name = data["name"] as? String else {
            return nil
        }

        self.id = id
        self.name = name
        self.type = AccountType(rawValue: data["type"] as? String ?? "") ?? .bank
        self.classification = AccountClassification(
            rawValue: data["classification"] as? String ?? ""
        ) ?? (self.type == .investments ? .nonLiquidAsset : .cash)
        self.cardId = data["cardId"] as? String
        self.isActive = data["isActive"] as? Bool ?? true
    }
}

enum AccountType: String, CaseIterable, Identifiable {
    case cash
    case bank
    case savings
    case credit
    case investments

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cash: return "Efectivo"
        case .bank: return "Banco"
        case .savings: return "Ahorros"
        case .credit: return "Crédito"
        case .investments: return "Inversiones"
        }
    }
}

enum AccountClassification: String, CaseIterable, Identifiable {
    case cash
    case nonLiquidAsset = "non_liquid_asset"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cash: return "Efectivo / líquida"
        case .nonLiquidAsset: return "Activo no líquido"
        }
    }
}

struct CreditCard: Identifiable {
    let id: String
    let name: String
    let bank: String
    let creditLimit: Double
    let billingDay: Int
    let paymentDueDay: Int
    let isActive: Bool
    let lastFour: String?
    let currency: String?

    init?(id: String, data: [String: Any]) {
        guard let name = data["name"] as? String else {
            return nil
        }

        self.id = id
        self.name = name
        self.bank = data["bank"] as? String ?? ""
        self.creditLimit = Transaction.amountValue(from: data["creditLimit"]) ?? 0
        self.billingDay = Transaction.integerValue(from: data["billingDay"]) ?? 1
        self.paymentDueDay = Transaction.integerValue(from: data["paymentDueDay"]) ?? 1
        self.isActive = data["isActive"] as? Bool ?? true
        self.lastFour = data["lastFour"] as? String
        self.currency = data["currency"] as? String
    }
}

struct Category: Identifiable {
    let id: String
    let name: String
    let type: CategoryType
    let isActive: Bool

    init?(id: String, data: [String: Any]) {
        guard let name = data["name"] as? String else {
            return nil
        }

        self.id = id
        self.name = name
        self.type = CategoryType(rawValue: data["type"] as? String ?? "") ?? .expense
        self.isActive = data["isActive"] as? Bool ?? true
    }
}

enum CategoryType: String, CaseIterable, Identifiable {
    case income
    case expense

    var id: String { rawValue }

    var label: String {
        switch self {
        case .income:
            return "Ingreso"
        case .expense:
            return "Gasto"
        }
    }
}

struct Transaction: Identifiable, Equatable {
    let id: String
    var type: TransactionType
    var amount: Double
    var date: String
    var description: String?
    var categoryId: String?
    var accountId: String?
    var destinationAccountId: String?
    var cardId: String?
    var paymentMethod: PaymentMethod?
    var isRecurring: Bool
    var gmailCategoryConfidence: String?
    var gmailCategoryReviewed: Bool
    var categorySource: CategoryClassificationSource?
    var gmailCategorySource: String?
    var gmailCategoryRuleName: String?

    var hasLowCategoryConfidence: Bool {
        gmailCategoryConfidence?.lowercased() == "low" && !gmailCategoryReviewed && classificationSource != .manual
    }

    init(
        id: String,
        type: TransactionType,
        amount: Double,
        date: String,
        description: String?,
        categoryId: String?,
        accountId: String?,
        destinationAccountId: String?,
        cardId: String?,
        paymentMethod: PaymentMethod?,
        isRecurring: Bool = false,
        gmailCategoryConfidence: String? = nil,
        gmailCategoryReviewed: Bool = false,
        categorySource: CategoryClassificationSource? = nil,
        gmailCategorySource: String? = nil,
        gmailCategoryRuleName: String? = nil
    ) {
        self.id = id
        self.type = type
        self.amount = amount
        self.date = date
        self.description = description
        self.categoryId = categoryId
        self.accountId = accountId
        self.destinationAccountId = destinationAccountId
        self.cardId = cardId
        self.paymentMethod = paymentMethod
        self.isRecurring = isRecurring
        self.gmailCategoryConfidence = gmailCategoryConfidence
        self.gmailCategoryReviewed = gmailCategoryReviewed
        self.categorySource = categorySource
        self.gmailCategorySource = gmailCategorySource
        self.gmailCategoryRuleName = gmailCategoryRuleName
    }

    init?(id: String, data: [String: Any]) {
        guard
            let typeValue = data["type"] as? String,
            let type = TransactionType(firestoreValue: typeValue),
            let amount = Transaction.amountValue(from: data["amount"]),
            let date = data["date"] as? String
        else {
            return nil
        }

        self.id = id
        self.type = type
        self.amount = amount
        self.date = date
        self.description = data["description"] as? String
        self.categoryId = data["categoryId"] as? String
        self.accountId = data["accountId"] as? String
        self.destinationAccountId = data["destinationAccountId"] as? String
        self.cardId = data["cardId"] as? String
        self.isRecurring = data["isRecurring"] as? Bool ?? false
        self.gmailCategoryConfidence = data["gmailCategoryConfidence"] as? String
        self.gmailCategoryReviewed = data["gmailCategoryReviewed"] as? Bool ?? false
        self.categorySource = (data["categorySource"] as? String).map(CategoryClassificationSource.stored)
            ?? (data["source"] as? String == "ios_widget" ? .manual : nil)
        self.gmailCategorySource = data["gmailCategorySource"] as? String
        self.gmailCategoryRuleName = data["gmailCategoryRuleName"] as? String

        if let paymentMethodValue = data["paymentMethod"] as? String {
            self.paymentMethod = PaymentMethod(rawValue: paymentMethodValue)
        } else {
            self.paymentMethod = nil
        }
    }

    static func amountValue(from value: Any?) -> Double? {
        if let value = value as? Double {
            return value
        }

        if let value = value as? Int {
            return Double(value)
        }

        if let value = value as? NSNumber {
            return value.doubleValue
        }

        return nil
    }

    static func integerValue(from value: Any?) -> Int? {
        if let value = value as? Int {
            return value
        }

        if let value = value as? Double {
            return Int(value)
        }

        if let value = value as? NSNumber {
            return value.intValue
        }

        return nil
    }

    var descriptionText: String {
        description?.nilIfEmpty ?? type.label
    }

    var formattedDate: String {
        guard let date = DateFormatter.controlCashDate.date(from: date) else {
            return self.date
        }

        return date.formatted(.dateTime.day().month(.abbreviated))
    }

    var signedAmount: String {
        let prefix = type == .income ? "+" : type == .transfer ? "" : "-"
        return "\(prefix)\(MoneyFormatter.string(amount))"
    }

    func firestoreData(isNew: Bool) -> [String: Any] {
        var data: [String: Any] = [
            "id": id,
            "type": type.rawValue,
            "amount": amount,
            "date": date,
            "isRecurring": isRecurring,
            "gmailCategoryReviewed": gmailCategoryReviewed,
            "updatedAt": FieldValue.serverTimestamp()
        ]

        if isNew {
            data["createdAt"] = FieldValue.serverTimestamp()
        }

        data["description"] = description ?? FieldValue.delete()
        data["categoryId"] = categoryId ?? FieldValue.delete()
        data["categorySource"] = categorySource?.rawValue ?? FieldValue.delete()
        data["accountId"] = accountId ?? FieldValue.delete()
        data["destinationAccountId"] = destinationAccountId ?? FieldValue.delete()
        data["cardId"] = cardId ?? FieldValue.delete()
        data["paymentMethod"] = paymentMethod?.rawValue ?? FieldValue.delete()

        return data
    }


    static let sampleTransactions = [
        Transaction(
            id: "t1",
            type: .income,
            amount: 7200,
            date: "2026-05-25",
            description: "Sueldo mayo",
            categoryId: "salary",
            accountId: "bcp",
            destinationAccountId: nil,
            cardId: nil,
            paymentMethod: nil
        ),
        Transaction(
            id: "t2",
            type: .expense,
            amount: 164.50,
            date: "2026-05-26",
            description: "Supermercado",
            categoryId: "food",
            accountId: nil,
            destinationAccountId: nil,
            cardId: "visa-bcp",
            paymentMethod: .credit
        ),
        Transaction(
            id: "t3",
            type: .expense,
            amount: 42,
            date: "2026-05-24",
            description: "Taxi",
            categoryId: "transport",
            accountId: "bcp",
            destinationAccountId: nil,
            cardId: nil,
            paymentMethod: .debit
        ),
        Transaction(
            id: "t4",
            type: .transfer,
            amount: 900,
            date: "2026-05-22",
            description: "Separar ahorros",
            categoryId: nil,
            accountId: "bcp",
            destinationAccountId: "bbva",
            cardId: nil,
            paymentMethod: nil
        ),
        Transaction(
            id: "t5",
            type: .cardPayment,
            amount: 350,
            date: "2026-05-20",
            description: "Pago Visa",
            categoryId: nil,
            accountId: "bcp",
            destinationAccountId: nil,
            cardId: "visa-bcp",
            paymentMethod: nil
        )
    ]
}

enum TransactionType: String, CaseIterable, Identifiable {
    case income
    case expense
    case transfer
    case cardPurchase = "card_purchase"
    case cardPayment = "card_payment"

    var id: String { rawValue }

    static let editorCases: [TransactionType] = [.income, .expense, .transfer, .cardPayment]

    init?(firestoreValue: String) {
        switch firestoreValue {
        case "cardPurchase":
            self = .cardPurchase
        case "cardPayment":
            self = .cardPayment
        default:
            self.init(rawValue: firestoreValue)
        }
    }

    var label: String {
        switch self {
        case .income:
            return "Ingreso"
        case .expense:
            return "Gasto"
        case .transfer:
            return "Transferencia"
        case .cardPurchase:
            return "Compra tarjeta"
        case .cardPayment:
            return "Pago tarjeta"
        }
    }

    var isExpense: Bool {
        self == .expense || self == .cardPurchase
    }

    var iconName: String {
        switch self {
        case .income:
            return "arrow.down.circle"
        case .expense:
            return "arrow.up.circle"
        case .transfer:
            return "arrow.left.arrow.right"
        case .cardPurchase:
            return "creditcard"
        case .cardPayment:
            return "creditcard.trianglebadge.exclamationmark"
        }
    }

    var tint: Color {
        switch self {
        case .income:
            return .controlSuccess
        case .expense, .cardPurchase:
            return .controlDanger
        case .transfer:
            return .controlAccent
        case .cardPayment:
            return .controlWarning
        }
    }

    var amountColor: Color {
        switch self {
        case .income:
            return .controlSuccess
        case .expense, .cardPurchase, .cardPayment:
            return .controlDanger
        case .transfer:
            return .white.opacity(0.86)
        }
    }
}

enum PaymentMethod: String, CaseIterable, Identifiable {
    case cash
    case debit
    case credit

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cash:
            return "Efectivo"
        case .debit:
            return "Débito"
        case .credit:
            return "Crédito"
        }
    }
}
