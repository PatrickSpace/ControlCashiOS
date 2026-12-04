//
//  ContentView.swift
//  ControlCash
//
//  Created by Patrick Lostaunau on 27/05/26.
//

import SwiftUI
import Combine
import FirebaseAuth

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var catalogsViewModel = CatalogsViewModel()
    @StateObject private var transactionsViewModel = TransactionsViewModel()
    @StateObject private var gmailViewModel = GmailViewModel()
    @StateObject private var gmailPush = GmailPushNotifications.shared
    @StateObject private var quickPaymentModel = QuickPaymentViewModel()
    @State private var quickPaymentRequested = false
    @State private var showsQuickPayment = false
    @State private var editorContext: TransactionEditorContext?
    @State private var transactionToDelete: Transaction?
    @State private var selectedTab: AppTab = .home
    @State private var budgetsNavigationID = UUID()

    private enum AppTab: Hashable {
        case home, transactions, planning, budgets, spending, emails, settings, cards, review, accounts
    }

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

    private var budgetWidgetChanges: some Publisher<Void, Never> {
        Publishers.Merge3(
            transactionsViewModel.$transactions.map { _ in () },
            catalogsViewModel.$budgets.map { _ in () },
            catalogsViewModel.$categories.map { _ in () }
        )
        .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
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
        .disabled(authViewModel.isDeletingAccount)
        .onAppear {
            handleSessionChange(authViewModel.user?.uid)
        }
        .onChange(of: authViewModel.user?.uid) { _, userId in
            handleSessionChange(userId)
        }
        .onChange(of: authViewModel.isResolvingSession) { _, _ in
            if !authViewModel.isResolvingSession, authViewModel.user == nil {
                BudgetWidgetSync.setSession(nil)
            }
            presentRequestedQuickPayment()
        }
        .onReceive(budgetWidgetChanges) { _ in
            publishBudgetWidget()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { publishBudgetWidget() }
        }
        .task(id: scenePhase == .active ? authViewModel.user?.uid : nil) {
            if scenePhase == .active { await gmailPush.refresh() }
        }
        .onChange(of: gmailPush.shouldOpenGmail, initial: true) { _, _ in
            showGmailFromNotification()
        }
        .onOpenURL { url in
            if QuickPaymentRoute.matches(url) {
                openQuickPayment()
            } else if BudgetWidget.matches(url) {
                budgetsNavigationID = UUID()
                selectedTab = .budgets
            }
        }
        .sheet(isPresented: $showsQuickPayment) {
            QuickPaymentView(model: quickPaymentModel, catalogs: catalogsViewModel)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var appTabs: some View {
        TabView(selection: $selectedTab) {
            homeTab.tag(AppTab.home)
            transactionsTab.tag(AppTab.transactions)
            planningTab.tag(AppTab.planning)
            budgetsTab.tag(AppTab.budgets)
            spendingTab.tag(AppTab.spending)
            emailsTab.tag(AppTab.emails)
            settingsTab.tag(AppTab.settings)
            cardsTab.tag(AppTab.cards)
            reviewTab.tag(AppTab.review)
            accountsTab.tag(AppTab.accounts)
        }
        .tint(.controlAccent)
        .sheet(item: $editorContext, onDismiss: presentRequestedQuickPayment) { context in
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
                onAddTransaction: openCreateTransaction,
                onEditTransaction: openEditTransaction,
                isLoading: transactionsViewModel.isLoading || !catalogsViewModel.areBudgetsLoaded,
                errorMessage: transactionsViewModel.errorMessage ?? catalogsViewModel.errorMessage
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
                transactions: sortedTransactions,
                accounts: accounts,
                userId: authViewModel.user?.uid,
                isPaymentReady: catalogsViewModel.isLoaded && !transactionsViewModel.isLoading &&
                    catalogsViewModel.errorMessage == nil && transactionsViewModel.errorMessage == nil,
                paymentErrorMessage: catalogsViewModel.errorMessage ?? transactionsViewModel.errorMessage
            )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        .tabItem {
            Label("Tarjetas", systemImage: "creditcard")
        }
    }

    private var spendingTab: some View {
        NavigationStack {
            SpendingScreen(
                transactions: transactions,
                categories: categories,
                cards: cards,
                isLoading: transactionsViewModel.isLoading ||
                    !catalogsViewModel.areCardsLoaded || !catalogsViewModel.areCategoriesLoaded,
                errorMessage: transactionsViewModel.errorMessage ?? catalogsViewModel.errorMessage
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
        .tabItem {
            Label("Consumo", systemImage: "chart.bar.xaxis")
        }
    }

    private var budgetsTab: some View {
        NavigationStack {
            BudgetsScreen(
                budgets: budgets,
                transactions: sortedTransactions,
                categories: categories,
                catalogs: catalogsViewModel
            )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .navigationBar)
        }
        .id(budgetsNavigationID)
        .tabItem {
            Label("Presupuestos", systemImage: "chart.pie")
        }
    }

    private var planningTab: some View {
        NavigationStack {
            PlanningScreen(catalogs: catalogsViewModel)
        }
        .tabItem { Label("Planificación", systemImage: "calendar.badge.clock") }
    }

    private var reviewTab: some View {
        NavigationStack {
            ExpenseReviewScreen(transactions: transactions, categories: categories, budgets: budgets,
                                isLoading: transactionsViewModel.isLoading || !catalogsViewModel.areCategoriesLoaded,
                                errorMessage: transactionsViewModel.errorMessage ?? catalogsViewModel.errorMessage,
                                onEdit: openEditTransaction)
        }
        .tabItem { Label("Revisar gastos", systemImage: "checklist") }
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

    private var emailsTab: some View {
        NavigationStack {
            GmailScreen(
                viewModel: gmailViewModel,
                authViewModel: authViewModel,
                accounts: accounts,
                cards: cards,
                categories: categories
            )
        }
        .tabItem {
            Label("Correos", systemImage: "envelope.badge")
        }
    }

    private var settingsTab: some View {
        NavigationStack {
            SettingsScreen(authViewModel: authViewModel, catalogsViewModel: catalogsViewModel,
                           quickPaymentModel: quickPaymentModel,
                           onQuickPayment: openQuickPayment)
        }
        .tabItem {
            Label("Configuración", systemImage: "gearshape")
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
        showsQuickPayment = false
        quickPaymentModel.setSession(userId)
        if userId != nil || !authViewModel.isResolvingSession {
            BudgetWidgetSync.setSession(userId)
        }
        if let userId {
            transactionsViewModel.startListening(userId: userId)
            catalogsViewModel.startListening(userId: userId)
            Task { await gmailViewModel.refreshConnection() }
        } else {
            transactionsViewModel.stopListening()
            catalogsViewModel.stopListening()
            gmailViewModel.reset()
        }
        presentRequestedQuickPayment()
        showGmailFromNotification()
    }

    private func showGmailFromNotification() {
        guard gmailPush.shouldOpenGmail, authViewModel.user != nil else { return }
        gmailPush.shouldOpenGmail = false
        selectedTab = .emails
    }

    private func publishBudgetWidget() {
        guard let userID = authViewModel.user?.uid,
              transactionsViewModel.hasLoadedTransactions(for: userID),
              catalogsViewModel.hasLoadedBudgetCatalogs(for: userID) else { return }
        BudgetWidgetSync.publish(userID: userID, transactions: sortedTransactions, budgets: budgets, categories: categories)
    }

    private func openQuickPayment() {
        guard !showsQuickPayment else { return }
        quickPaymentRequested = true
        if editorContext != nil {
            editorContext = nil
        } else {
            presentRequestedQuickPayment()
        }
    }

    private func presentRequestedQuickPayment() {
        guard quickPaymentRequested, !authViewModel.isResolvingSession,
              authViewModel.user != nil, editorContext == nil else { return }
        quickPaymentRequested = false
        quickPaymentModel.clearReceipt()
        showsQuickPayment = true
    }

}

#Preview {
    ContentView()
}
