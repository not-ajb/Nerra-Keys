import SwiftUI
import WebKit

/// Sony's sign-in page inside the app. The password goes only to Sony's page;
/// the app catches Sony's redirect and keeps only the account ID.
struct PSNLoginView: View {
    let onAccount: (PSNAccountID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var attempt = PSNLoginAttempt.begin()
    @State private var error: String?
    @State private var working = false

    var body: some View {
        NavigationStack {
            ZStack {
                PSNWebView(attempt: attempt, onCallback: handle)
                if working { ProgressView("Getting your account ID…").padding().background(.thinMaterial, in: .rect(cornerRadius: 12)) }
            }
            .navigationTitle("Sign in to PSN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .alert("Sign-in failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Try again") { attempt = PSNLoginAttempt.begin() }
                Button("Cancel", role: .cancel) { dismiss() }
            } message: { Text(error ?? "") }
        }
    }

    private func handle(_ url: URL) {
        guard let code = attempt.code(from: url) else {
            error = "Sony's page didn't return a valid sign-in. Try again."
            return
        }
        working = true
        Task {
            defer { working = false }
            do {
                let id = try await PSNClient().accountID(forCode: code)
                onAccount(id)
                dismiss()
            } catch {
                self.error = "Couldn't get your account ID from PSN. Check your connection and try again."
            }
        }
    }
}

private struct PSNWebView: UIViewRepresentable {
    let attempt: PSNLoginAttempt
    let onCallback: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCallback: onCallback) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        context.coordinator.loaded = attempt.state
        view.load(URLRequest(url: attempt.authorizeURL))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.onCallback = onCallback
        if context.coordinator.loaded != attempt.state {
            context.coordinator.loaded = attempt.state
            context.coordinator.reset()
            view.load(URLRequest(url: attempt.authorizeURL))
        }
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        var onCallback: (URL) -> Void
        var loaded = ""
        init(onCallback: @escaping (URL) -> Void) { self.onCallback = onCallback }

        private var handled = false
        func reset() { handled = false }

        /// True (and reported once) when `url` is Sony's redirect back to Remote Play.
        private func catchRedirect(_ url: URL?) -> Bool {
            guard let url, url.host == PSNAuth.redirectHost, url.path == PSNAuth.redirectPath else { return false }
            if !handled { handled = true; onCallback(url) }
            return true
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            catchRedirect(action.request.url) ? .cancel : .allow
        }

        func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
            if catchRedirect(webView.url) { webView.stopLoading() }
        }
    }
}
