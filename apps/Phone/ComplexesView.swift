import SwiftUI
import WebKit

// Видео (перенос /complexes): комплексы упражнений и тренировки роликом; ролик — Instagram или YouTube во встроенном окне.

struct EmbedInfo: Decodable, Hashable { let src: String; let vertical: Bool; let kind: String }
struct ComplexItem: Decodable, Identifiable, Hashable {
    let id: String, title: String, note: String, kind: String, url: String
    let embed: EmbedInfo?
}

extension API {
    func complexes() async throws -> [ComplexItem] { try JSONDecoder().decode([ComplexItem].self, from: try await get("v1/complexes")) }
}

struct ComplexesView: View {
    private enum Tab: String, CaseIterable { case complex = "Комплексы упражнений", workout = "Тренировки роликом" }
    @State private var tab: Tab = .complex
    @State private var items: [ComplexItem] = []
    @State private var loaded = false
    @State private var error = ""

    private var shown: [ComplexItem] { items.filter { $0.kind == (tab == .complex ? "COMPLEX" : "WORKOUT") } }

    var body: some View {
        List {
            Picker("", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) } }
                .pickerStyle(.segmented).listRowBackground(Color.clear).accessibilityIdentifier("cx-tabs")
            if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear) }
            ForEach(shown) { c in
                NavigationLink { ComplexDetailView(item: c) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.title).font(.system(size: 16, weight: .bold)).foregroundStyle(T.text)
                        if !c.note.isEmpty { Text(c.note).font(.caption).foregroundStyle(T.textSecondary).lineLimit(1) }
                    }
                }.listRowBackground(T.surface).accessibilityIdentifier("cx-\(c.title)")
            }
            if loaded && shown.isEmpty && error.isEmpty { Text(tr("Пока пусто.")).foregroundStyle(T.textSecondary).listRowBackground(Color.clear) }
        }
        .scrollContentBackground(.hidden).background(T.bg).navigationTitle(tr("Видео")).navigationBarTitleDisplayMode(.large)
        .task { do { items = try await API.shared.complexes(); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
    }
}

struct ComplexDetailView: View {
    let item: ComplexItem
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let e = item.embed, let u = URL(string: e.src) {
                    EmbedWeb(url: u, instagram: e.kind == "instagram")
                        .aspectRatio(e.kind == "instagram" ? 4.0 / 5.0 : (e.vertical ? 9.0 / 16.0 : 16.0 / 9.0), contentMode: .fit)
                        .frame(maxWidth: e.vertical ? 380 : 560).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 16)).accessibilityIdentifier("cx-video")
                } else if let u = URL(string: item.url) {
                    SwiftUI.Link(tr("Открыть ролик"), destination: u).accessibilityIdentifier("cx-open")
                }
                if !item.note.isEmpty { Text(item.note).font(.system(size: 15)).accessibilityIdentifier("cx-note") }
            }.padding(16)
        }
        .background(T.bg.ignoresSafeArea()).navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
    }
}

/// У Instagram вместе с видео приходит шапка профиля: окно сдвигается вверх, как на сайте.
struct EmbedWeb: UIViewRepresentable {
    let url: URL
    let instagram: Bool
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration(); c.allowsInlineMediaPlayback = true; c.mediaTypesRequiringUserActionForPlayback = []
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false; w.backgroundColor = .black; w.scrollView.isScrollEnabled = false
        w.load(URLRequest(url: url))
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}
}
