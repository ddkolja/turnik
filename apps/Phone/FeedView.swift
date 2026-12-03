import SwiftUI

// Лента сообщества (перенос /community): посты, лайки, комментарии, жалобы, блокировки.

struct FeedAuthor: Decodable, Hashable { let id: String, name: String }
struct FeedMedia: Decodable, Identifiable, Hashable { let id: String, kind: String, url: String }
struct FeedPost: Decodable, Identifiable, Hashable {
    let id: String
    let content: String?
    let createdAt: Date
    var likesCount: Int
    var commentsCount: Int
    let viewsCount: Int
    let media: [FeedMedia]
    let videoEmbed: EmbedInfo?
    let visibility: String
    var likedByMe: Bool
    let isMine: Bool
    let author: FeedAuthor
}
struct FeedComment: Decodable, Identifiable, Hashable {
    let id: String, content: String
    let createdAt: Date
    let isMine: Bool
    let author: FeedAuthor
}
private struct PostsReply: Decodable { let posts: [FeedPost] }
private struct CommentsReply: Decodable { let comments: [FeedComment] }
private struct LikeReply: Decodable { let liked: Bool, likesCount: Int }

private let feedDecoder: JSONDecoder = {
    let d = JSONDecoder()
    let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let g = ISO8601DateFormatter()
    d.dateDecodingStrategy = .custom { dec in
        let s = try dec.singleValueContainer().decode(String.self)
        guard let v = f.date(from: s) ?? g.date(from: s) else { throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: s)) }
        return v
    }
    return d
}()

extension API {
    func feed(tab: String) async throws -> [FeedPost] { try feedDecoder.decode(PostsReply.self, from: try await get("v1/posts?tab=\(tab)")).posts }
    func createPost(text: String, video: String, friends: Bool) async throws {
        let b: [String: Any] = ["content": text, "videoUrl": video, "visibility": friends ? "FRIENDS" : "PUBLIC"]
        _ = try await send("POST", "v1/posts", body: try JSONSerialization.data(withJSONObject: b))
    }
    func deletePost(_ id: String) async throws { _ = try await send("DELETE", "v1/posts/\(id)", body: nil) }
    func likePost(_ id: String) async throws -> (Bool, Int) {
        let r = try JSONDecoder().decode(LikeReply.self, from: try await send("POST", "v1/posts/\(id)/like", body: nil)); return (r.liked, r.likesCount)
    }
    func reportPost(_ id: String) async throws { _ = try await send("POST", "v1/posts/\(id)/report", body: try JSONSerialization.data(withJSONObject: ["reason": "жалоба из приложения"])) }
    func viewPost(_ id: String) async { _ = try? await send("POST", "v1/posts/\(id)/view", body: nil) }
    func blockUser(_ id: String) async throws { _ = try await send("PUT", "v1/users/\(id)/block", body: nil) }
    func comments(_ id: String) async throws -> [FeedComment] { try feedDecoder.decode(CommentsReply.self, from: try await get("v1/posts/\(id)/comments")).comments }
    func addComment(_ id: String, _ text: String) async throws { _ = try await send("POST", "v1/posts/\(id)/comments", body: try JSONSerialization.data(withJSONObject: ["content": text])) }
    func deleteComment(_ id: String, _ cid: String) async throws { _ = try await send("DELETE", "v1/posts/\(id)/comments/\(cid)", body: nil) }
}

private func postTag(_ p: FeedPost) -> String { String((p.content ?? p.id).prefix(24)) }

private func ago(_ d: Date) -> String {
    let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "ru_RU"); f.unitsStyle = .short
    return f.localizedString(for: d, relativeTo: Date())
}

struct FeedView: View {
    @State private var tab = "all"
    @State private var posts: [FeedPost] = []
    @State private var loaded = false
    @State private var error = ""
    @State private var text = ""
    @State private var video = ""
    @State private var friendsOnly = false
    @State private var sending = false
    @State private var commenting: FeedPost?

    var body: some View {
        NavigationStack {
            List {
                Picker("", selection: $tab) { Text("Все").tag("all"); Text("Друзья").tag("friends") }
                    .pickerStyle(.segmented).listRowBackground(Color.clear).accessibilityIdentifier("feed-tabs")
                composer
                if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear).accessibilityIdentifier("feed-error") }
                ForEach(posts) { p in postRow(p) }
                if loaded && posts.isEmpty && error.isEmpty { Text("Пока здесь тихо. Будь первым!").foregroundStyle(T.textSecondary).frame(maxWidth: .infinity).listRowBackground(Color.clear).accessibilityIdentifier("feed-empty") }
            }
            .scrollContentBackground(.hidden).background(T.bg.ignoresSafeArea())
            .navigationTitle("Сообщество").navigationBarTitleDisplayMode(.large)
            .refreshable { await load() }
            .task(id: tab) { await load() }
            .sheet(item: $commenting) { p in CommentsSheet(post: p) { Task { await load() } } }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Чем поделишься? Расскажи о тренировке…", text: $text, axis: .vertical).lineLimit(2...5).accessibilityIdentifier("feed-text")
            TextField("Ссылка на ролик (Instagram или YouTube)", text: $video).textInputAutocapitalization(.never).autocorrectionDisabled().font(.footnote).accessibilityIdentifier("feed-video")
            HStack {
                Toggle("Только друзьям", isOn: $friendsOnly).font(.footnote).accessibilityIdentifier("feed-friends")
                Button("Опубликовать") { Task { await send() } }.buttonStyle(.borderedProminent).tint(T.accent)
                    .disabled(sending || (text.trimmingCharacters(in: .whitespaces).isEmpty && video.trimmingCharacters(in: .whitespaces).isEmpty)).accessibilityIdentifier("feed-send")
            }
        }.padding(.vertical, 4).listRowBackground(T.surface)
    }

    private func postRow(_ p: FeedPost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(String(p.author.name.prefix(1)).uppercased()).font(.system(size: 15, weight: .heavy)).frame(width: 36, height: 36).background(T.border, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.author.name).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    Text(ago(p.createdAt)).font(.caption).foregroundStyle(T.textSecondary)
                }
                Spacer()
                Menu {
                    if p.isMine { Button("Удалить", role: .destructive) { Task { await run { try await API.shared.deletePost(p.id) } } } }
                    else {
                        Button("Пожаловаться") { Task { await run { try await API.shared.reportPost(p.id) } } }
                        Button("Заблокировать автора", role: .destructive) { Task { await run { try await API.shared.blockUser(p.author.id) } } }
                    }
                } label: { Image(systemName: "ellipsis").frame(width: 36, height: 36).contentShape(Rectangle()) }.accessibilityIdentifier("post-menu-\(postTag(p))")
            }
            if let c = p.content, !c.isEmpty { Text(c).font(.system(size: 15)).foregroundStyle(.white).accessibilityIdentifier("post-text-\(postTag(p))") }
            ForEach(p.media) { m in
                if m.kind == "PHOTO", let u = URL(string: m.url, relativeTo: API.shared.base) {
                    AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Rectangle().fill(T.border) }
                        .frame(maxWidth: .infinity).frame(height: 220).clipped().clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            if let e = p.videoEmbed, let u = URL(string: e.src) {
                EmbedWeb(url: u, instagram: e.kind == "instagram").frame(height: e.vertical ? 420 : 200).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            if p.visibility == "FRIENDS" { Text("Только друзьям").font(.caption.weight(.bold)).foregroundStyle(T.textSecondary) }
            HStack(spacing: 18) {
                Button { Task { await like(p) } } label: { Label("\(p.likesCount)", systemImage: p.likedByMe ? "heart.fill" : "heart").foregroundStyle(p.likedByMe ? T.accent : T.textSecondary) }
                    .buttonStyle(.borderless).accessibilityIdentifier("post-like-\(postTag(p))")
                Button { commenting = p } label: { Label("\(p.commentsCount)", systemImage: "bubble.left").foregroundStyle(T.textSecondary) }
                    .buttonStyle(.borderless).accessibilityIdentifier("post-comments-\(postTag(p))")
                Label("\(p.viewsCount)", systemImage: "eye").font(.footnote).foregroundStyle(T.textSecondary)
            }
        }
        .padding(.vertical, 4).listRowBackground(T.surface)
        .task { await API.shared.viewPost(p.id) }
    }

    private func load() async {
        do { posts = try await API.shared.feed(tab: tab); error = "" } catch { self.error = error.localizedDescription }
        loaded = true
    }
    private func run(_ f: () async throws -> Void) async {
        do { try await f(); await load() } catch { self.error = error.localizedDescription }
    }
    private func send() async {
        sending = true; defer { sending = false }
        do { try await API.shared.createPost(text: text, video: video, friends: friendsOnly); text = ""; video = ""; friendsOnly = false; await load() } catch { self.error = error.localizedDescription }
    }
    private func like(_ p: FeedPost) async {
        guard let i = posts.firstIndex(where: { $0.id == p.id }) else { return }
        if let (liked, n) = try? await API.shared.likePost(p.id) { posts[i].likedByMe = liked; posts[i].likesCount = n }
    }
}

struct CommentsSheet: View {
    let post: FeedPost
    var onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var items: [FeedComment] = []
    @State private var text = ""
    @State private var error = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { c in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.author.name).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            Text(c.content).font(.system(size: 15)).foregroundStyle(.white).accessibilityIdentifier("comment-\(c.content)")
                        }
                        Spacer()
                        if c.isMine { Button { Task { await run { try await API.shared.deleteComment(post.id, c.id) } } } label: { Image(systemName: "xmark") }.buttonStyle(.borderless).accessibilityIdentifier("comment-del-\(c.content)") }
                    }.listRowBackground(T.surface)
                }
                if items.isEmpty && error.isEmpty { Text("Комментариев пока нет.").foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("comments-empty") }
                if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear) }
                HStack {
                    TextField("Написать комментарий", text: $text).accessibilityIdentifier("comment-text")
                    Button("Отправить") { Task { let t = text; await run { try await API.shared.addComment(post.id, t) }; text = "" } }
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("comment-send")
                }.listRowBackground(T.surface)
            }
            .scrollContentBackground(.hidden).background(T.bg).navigationTitle("Комментарии").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() }.accessibilityIdentifier("comments-close") } }
            .task { await load() }
        }
    }

    private func load() async { do { items = try await API.shared.comments(post.id); error = "" } catch { self.error = error.localizedDescription } }
    private func run(_ f: () async throws -> Void) async { do { try await f(); await load(); onChange() } catch { self.error = error.localizedDescription } }
}
