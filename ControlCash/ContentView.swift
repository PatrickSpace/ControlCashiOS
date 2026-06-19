//
//  ContentView.swift
//  ControlCash
//
//  Created by Patrick Lostaunau on 27/05/26.
//

import SwiftUI
import FirebaseAuth

struct ContentView: View {
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var catalogsViewModel = CatalogsViewModel()
    @StateObject private var transactionsViewModel = TransactionsViewModel()
    @State private var editorContext: TransactionEditorContext?
    @State private var transactionToDelete: Transaction?

    private var accounts: [Account] {
        catalogsViewModel.accounts
    }

    private var cards: [CreditCard] {
        catalogsViewModel.cards
    }

    private var categories: [Category] {
        catalogsViewModel.categories
    }

    private var budgets: [Budget] {
        catalogsViewModel.budgets
    }

    private var transactions: [Transaction] {
        transactionsViewModel.transactions
    }

    private var sortedTransactions: [Transaction] {
        transactions.sorted { $0.date > $1.date }
    }

    var body: some View {
        Group {
            if authViewModel.isResolvingSession {
                SplashScreen()
            } else if authViewModel.user == nil {
                LoginScreen(authViewModel: authViewModel)
            } else {
                appTabs
            }
        }
        .onAppear {
            handleSessionChange(authViewModel.user?.uid)
        }
        .onChange(of: authViewModel.user?.uid) { _, userId in
            handleSessionChange(userId)
        }
    }

    private var appTabs: some View {
        TabView {
            homeTab
            cardsTab
            budgetsTab
            transactionsTab
            accountsTab
        }
        .tint(.controlAccent)
        .sheet(item: $editorContext) { context in
            TransactionEditorView(
                context: context,
                accounts: accounts,
                cards: cards,
                categories: categories,
                onSave: saveTransaction
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .confirmationDialog(
            "Eliminar transacción",
            isPresented: deleteDialogBinding,
            titleVisibility: .visible,
            presenting: transactionToDelete
        ) { transaction in
            Button("Eliminar", role: .destructive) {
                delete(transaction)
            }

            Button("Cancelar", role: .cancel) {
                transactionToDelete = nil
            }
        } message: { transaction in
            Text("Se eliminará \(transaction.descriptionText). Esta acción no se puede deshacer.")
        }
    }

    private var homeTab: some View {
        NavigationStack {
            HomeScreen(
                authGreeting: authViewModel.greeting,
                transactions: sortedTransactions,
                accounts: accounts,
                cards: cards,
                categories: categories,
                budgets: budgets,
                onSignOut: authViewModel.signOut,
                onAddTransaction: openCreateTransaction
            )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        .tabItem {
            Label("Home", systemImage: "house")
        }
    }

    private var transactionsTab: some View {
        NavigationStack {
            transactionsScreen
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        .tabItem {
            Label("Transacciones", systemImage: "arrow.left.arrow.right")
        }
    }

    private var cardsTab: some View {
        NavigationStack {
            CreditCardsScreen(
                cards: cards,
                transactions: sortedTransactions
            )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        .tabItem {
            Label("Tarjetas", systemImage: "creditcard")
        }
    }

    private var budgetsTab: some View {
        NavigationStack {
            BudgetsScreen(
                budgets: budgets,
                transactions: sortedTransactions,
                categories: categories
            )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        .tabItem {
            Label("Presupuestos", systemImage: "chart.pie")
        }
    }

    private var accountsTab: some View {
        NavigationStack {
            AccountsScreen(
                accounts: accounts,
                transactions: sortedTransactions,
                onAdjustBalance: saveTransaction
            )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        .tabItem {
            Label("Cuentas", systemImage: "wallet.pass")
        }
    }

    private var transactionsScreen: some View {
        TransactionsScreen(
            transactions: sortedTransactions,
            isLoading: transactionsViewModel.isLoading,
            errorMessage: transactionsViewModel.errorMessage ?? catalogsViewModel.errorMessage,
            accounts: accounts,
            cards: cards,
            categories: categories,
            onAdd: openCreateTransaction,
            onEdit: openEditTransaction,
            onDelete: confirmDeleteTransaction
        )
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(
            get: { transactionToDelete != nil },
            set: { isPresented in
                if !isPresented {
                    transactionToDelete = nil
                }
            }
        )
    }

    private func openCreateTransaction() {
        editorContext = .create(accounts: accounts, cards: cards, categories: categories)
    }

    private func openEditTransaction(_ transaction: Transaction) {
        editorContext = .edit(transaction)
    }

    private func confirmDeleteTransaction(_ transaction: Transaction) {
        transactionToDelete = transaction
    }

    private func saveTransaction(_ transaction: Transaction) {
        transactionsViewModel.save(transaction)
    }

    private func delete(_ transaction: Transaction) {
        transactionsViewModel.delete(transaction)
        transactionToDelete = nil
    }

    private func handleSessionChange(_ userId: String?) {
        if let userId {
            transactionsViewModel.startListening(userId: userId)
            catalogsViewModel.startListening(userId: userId)
        } else {
            transactionsViewModel.stopListening()
            catalogsViewModel.stopListening()
        }
    }

}

#Preview {
    ContentView()
}
