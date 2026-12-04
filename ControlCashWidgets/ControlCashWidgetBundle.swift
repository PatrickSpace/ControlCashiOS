import SwiftUI
import WidgetKit

@main
struct ControlCashWidgetBundle: WidgetBundle {
    var body: some Widget {
        ControlCashQuickPaymentWidget()
        BudgetSummaryWidget()
        BudgetDetailWidget()
    }
}
