import SwiftUI

struct QuickPaymentSettingsScreen: View {
    @ObservedObject var model: QuickPaymentViewModel
    @ObservedObject var catalogs: CatalogsViewModel
    let onOpen: () -> Void

    var body: some View {
        ZStack {
            ControlCashBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label("Tu pago, al instante", systemImage: "creditcard.fill")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    QuickPaymentCardPicker(model: model, catalogs: catalogs)
                    ControlPanel { QuickPaymentNotificationSettings() }
                    ControlPanel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Añade el widget").font(.headline)
                            Text("Mantén pulsada la pantalla de inicio, toca Editar → Añadir widget y busca ControlCash. Elige Pago rápido y añádelo.")
                            Text("Al tocarlo se abrirán el importe, la descripción y la categoría, con tu tarjeta seleccionada y la fecha de hoy.")
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .font(.subheadline).foregroundStyle(.white)
                    }
                    Button(model.pending == nil ? "Probar pago rápido" : "Ver pago pendiente", action: onOpen)
                        .buttonStyle(.borderedProminent)
                }
                .padding(20)
            }
        }
        .navigationTitle("Widget de pagos")
        .navigationBarTitleDisplayMode(.inline)
        .tint(.controlAccent)
    }
}
