import SwiftUI
import Observation
import WebKit

struct BrowserTab: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var urlString: String
    var isLoading: Bool = false
    init(id: UUID = UUID(), title: String = "New tab", urlString: String = "https://www.apple.com") {
        self.id = id; self.title = title; self.urlString = urlString
    }
}

@MainActor @Observable
final class BrowserLibrary {
    private let tabsKey = "aster.browser.tabs.v1"
    private let userAgentKey = "aster.browser.user-agent.v1"
    var tabs: [BrowserTab]
    var selectedID: UUID
    var userAgent: String

    static let defaultUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Version/17.0 Mobile/15E148 Safari/604.1"

    init() {
        tabs = (try? JSONDecoder().decode([BrowserTab].self, from: UserDefaults.standard.data(forKey: tabsKey) ?? Data())) ?? [BrowserTab()]
        if tabs.isEmpty { tabs = [BrowserTab()] }
        selectedID = tabs[0].id
        userAgent = UserDefaults.standard.string(forKey: userAgentKey) ?? ""
    }

    func setUserAgent(_ value: String) {
        userAgent = String(value.prefix(512))
        UserDefaults.standard.set(userAgent, forKey: userAgentKey)
    }

    func clearWebsiteData() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await withCheckedContinuation { continuation in
            WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
    }

    var selectedIndex: Int { tabs.firstIndex(where: { $0.id == selectedID }) ?? 0 }
    func addTab() { let tab = BrowserTab(); tabs.append(tab); selectedID = tab.id; persist() }
    func close(_ tab: BrowserTab) { tabs.removeAll { $0.id == tab.id }; if tabs.isEmpty { tabs = [BrowserTab()] }; if !tabs.contains(where: { $0.id == selectedID }) { selectedID = tabs[0].id }; persist() }
    func update(_ tab: BrowserTab) { if let index = tabs.firstIndex(where: { $0.id == tab.id }) { tabs[index] = tab; persist() } }
    private func persist() { if let data = try? JSONEncoder().encode(tabs) { UserDefaults.standard.set(data, forKey: tabsKey) } }
}

struct BrowserView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: BrowserLibrary
    @State private var address = ""
    @State private var webView = WKWebView()
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var loading = false
    @State private var showingSettings = false

    private var currentTab: BrowserTab { library.tabs[library.selectedIndex] }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                tabStrip
                HStack(spacing: 8) {
                    Button { webView.goBack() } label: { Image(systemName: "chevron.left") }.disabled(!canGoBack)
                    Button { webView.goForward() } label: { Image(systemName: "chevron.right") }.disabled(!canGoForward)
                    TextField("Enter address or search", text: $address)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        .textFieldStyle(.roundedBorder).onSubmit { navigate() }
                    Button { navigate() } label: { Image(systemName: loading ? "xmark" : "arrow.right") }
                }.padding(10).background(.bar)
                WebContainer(webView: webView, onChange: updateState)
            }
            .navigationTitle("Browser")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Browser settings")
                }
            }
            .sheet(isPresented: $showingSettings) { BrowserSettingsView(library: library) }
            .onAppear { loadCurrentTab() }
            .onChange(of: library.selectedID) { _, _ in loadCurrentTab() }
            .onChange(of: library.userAgent) { _, newValue in
                library.setUserAgent(newValue)
                webView.customUserAgent = newValue.isEmpty ? nil : newValue
                webView.reload()
            }
        }
    }

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(library.tabs) { tab in
                    HStack(spacing: 6) {
                        Button { library.selectedID = tab.id } label: { Text(tab.title).lineLimit(1).font(.caption) }
                        Button { library.close(tab) } label: { Image(systemName: "xmark").font(.caption2) }
                    }.padding(.horizontal, 9).padding(.vertical, 7)
                        .background(tab.id == library.selectedID ? Color.indigo.opacity(0.15) : Color.secondary.opacity(0.08), in: Capsule())
                }
                Button { library.addTab() } label: { Image(systemName: "plus") }.padding(8)
            }.padding(.horizontal, 10).padding(.vertical, 7)
        }.background(Color(uiColor: .systemGroupedBackground))
    }

    private func navigate() {
        var value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if !value.contains("://") { value = value.contains(" ") ? "https://www.google.com/search?q=\(value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value)" : "https://\(value)" }
        guard let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        webView.load(URLRequest(url: url)); var tab = currentTab; tab.urlString = value; tab.title = url.host ?? value; library.update(tab)
    }

    private func loadCurrentTab() {
        address = currentTab.urlString
        webView.customUserAgent = library.userAgent.isEmpty ? nil : library.userAgent
        if let url = URL(string: currentTab.urlString) { webView.load(URLRequest(url: url)) }
    }

    private func updateState(_ webView: WKWebView) {
        canGoBack = webView.canGoBack; canGoForward = webView.canGoForward; loading = webView.isLoading
        address = webView.url?.absoluteString ?? address
        var tab = currentTab; tab.urlString = address; tab.title = webView.title?.isEmpty == false ? (webView.title ?? tab.title) : (webView.url?.host ?? tab.title); tab.isLoading = loading; library.update(tab)
    }
}

private struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    let onChange: (WKWebView) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }
    func makeUIView(context: Context) -> WKWebView { webView.navigationDelegate = context.coordinator; return webView }
    func updateUIView(_ webView: WKWebView, context: Context) {}
    final class Coordinator: NSObject, WKNavigationDelegate {
        let onChange: (WKWebView) -> Void
        init(onChange: @escaping (WKWebView) -> Void) { self.onChange = onChange }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { onChange(webView) }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { onChange(webView) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { onChange(webView) }
    }
}
