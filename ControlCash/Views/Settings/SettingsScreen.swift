import SwiftUI

struct SettingsScreen: View {
    @ObservedObject var authViewModel: AuthViewModel
    @State private var showsDeleteConfirmation = false
    @State private var deletionPassword = ""
    @ObservedObject var catalogsViewModel: CatalogsViewModel
    @ObservedObject var quickPaymentModel: QuickPaymentViewModel
    let onQuickPayment: () -> Void

    private var expenseCategories: [Category] {
        catalogsViewModel.categories.filter { $0.type == .expense && $0.isActive }
    }

    var body: some View {
        ZStack {
            ControlCashBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    ControlPanel {
                        VStack(spacing: 0) {
                            NavigationLink {
                                QuickPaymentSettingsScreen(model: quickPaymentModel,
                                                           catalogs: catalogsViewModel,
                                                           onOpen: onQuickPayment)
                            } label: {
                                SettingsDestinationRow(
                                    title: "Widget de pagos",
                                    caption: "Tarjeta predeterminada y notificaciones",
                                    systemName: "square.grid.2x2.fill"
                                )
                            }

                            divider

                            NavigationLink {
                                AccountsSettingsScreen(viewModel: catalogsViewModel)
                            } label: {
                                SettingsDestinationRow(
                                    title: "Cuentas",
                                    caption: "\(catalogsViewModel.accounts.count) registradas",
                                    systemName: "wallet.pass"
                                )
                            }

                            divider

                            NavigationLink {
                                CardsSettingsScreen(viewModel: catalogsViewModel)
                            } label: {
                                SettingsDestinationRow(
                                    title: "Tarjetas",
                                    caption: "\(catalogsViewModel.cards.count) registradas",
                                    systemName: "creditcard"
                                )
                            }

                            divider

                            NavigationLink {
                                CategoriesSettingsScreen(viewModel: catalogsViewModel)
                            } label: {
                                SettingsDestinationRow(
                                    title: "Categorías",
                                    caption: "\(catalogsViewModel.categories.count) registradas",
                                    systemName: "square.grid.2x2"
                                )
                            }

                            divider

                            NavigationLink {
                                GmailCategoryRulesScreen(categories: expenseCategories)
                            } label: {
                                SettingsDestinationRow(
                                    title: "Categorías de correos",
                                    caption: "Reglas por comercio o descripción",
                                    systemName: "tag"
                                )
                            }

                            divider

                            NavigationLink {
                                BudgetsSettingsScreen(viewModel: catalogsViewModel)
                            } label: {
                                SettingsDestinationRow(
                                    title: "Presupuestos",
                                    caption: "\(Budget.monthlyTemplates(from: catalogsViewModel.budgets).count) registrados",
                                    systemName: "chart.pie"
                                )
                            }
                        }
                    }

                    ControlPanel {
                        VStack(alignment: .leading, spacing: 18) {
                            Link("Política de privacidad", destination: URL(string: "https://control-cash-front-web.vercel.app/privacidad")!)
                            Link("Soporte", destination: URL(string: "https://control-cash-front-web.vercel.app/soporte")!)
                            Button("Eliminar cuenta", role: .destructive) {
                                authViewModel.errorMessage = nil
                                showsDeleteConfirmation = true
                            }
                            .foregroundStyle(Color.controlDanger)
                            .disabled(authViewModel.isDeletingAccount)
                            if authViewModel.isDeletingAccount {
                                ProgressView("Eliminando cuenta…")
                            }
                            if let message = authViewModel.errorMessage {
                                Text(message).font(.footnote).foregroundStyle(Color.controlDanger)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let errorMessage = catalogsViewModel.errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(Color.controlWarning)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .alert("¿Eliminar tu cuenta y sus datos?", isPresented: $showsDeleteConfirmation) {
            if authViewModel.deletionRequiresPassword {
                SecureField("Contraseña actual", text: $deletionPassword)
            }
            Button("Cancelar", role: .cancel) { deletionPassword = "" }
            Button("Eliminar definitivamente", role: .destructive) {
                let password = deletionPassword
                deletionPassword = ""
                Task { await authViewModel.deleteAccount(password: password) }
            }
        } message: {
            Text("Se borrarán tu cuenta, movimientos, cuentas, tarjetas, categorías, presupuestos y reglas. Se desconectará Gmail y se eliminarán sus credenciales. Esta acción no se puede deshacer. Te pediremos verificar tu identidad.")
        }
        .navigationTitle("Configuración")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedIcon(systemName: "gearshape.2", color: .controlAccent, size: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("Configuración")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Text("Administra los catálogos de ControlCash")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))
            }
        }
    }

    private var divider: some View {
        Divider().overlay(.white.opacity(0.10))
    }
}

private struct SettingsDestinationRow: View {
    let title: String
    let caption: String
    let systemName: String

    var body: some View {
        HStack(spacing: 12) {
            RoundedIcon(systemName: systemName, color: .controlAccent, size: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)

                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.42))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 12)
    }
}
