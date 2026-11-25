import SwiftUI
import WebKit

struct GmailEmailHTMLView: View {
    let preview: GmailExpensePreview
    let loader: () async throws -> GmailEmailBody

    @Environment(\.dismiss) private var dismiss
    @State private var emailBody: GmailEmailBody?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if let emailBody {
                    VStack(spacing: 0) {
                        if emailBody.truncated {
                            Label("El correo fue truncado para mostrarlo de forma segura.", systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(Color.controlWarning)
                                .padding()
                        }
                        SafeEmailWebView(html: emailBody.html)
                    }
                } else if let errorMessage {
                    ContentUnavailableView(
                        "No se pudo abrir el correo",
                        systemImage: "envelope.badge.exclamationmark",
                        description: Text(errorMessage)
                    )
                } else {
                    ProgressView("Recuperando correo…")
                }
            }
            .navigationTitle(preview.subject)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
        .task {
            do {
                emailBody = try await loader()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct SafeEmailWebView: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .white
        webView.loadHTMLString(isolatedDocument, baseURL: nil)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    private var isolatedDocument: String {
        let policy = "default-src 'none'; img-src data:; style-src 'unsafe-inline'; font-src data:; form-action 'none'; base-uri 'none'"
        let head = """
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(policy)">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>body{margin:0;padding:16px;overflow-wrap:anywhere;background:#fff;color:#111}img{max-width:100%;height:auto}a{pointer-events:none}</style>
        """

        if html.range(of: "<head", options: .caseInsensitive) != nil {
            return html.replacingOccurrences(
                of: "<head([^>]*)>",
                with: "<head$1>\(head)",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return "<!doctype html><html><head>\(head)</head><body>\(html)</body></html>"
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(navigationAction.navigationType == .other ? .allow : .cancel)
        }
    }
}
