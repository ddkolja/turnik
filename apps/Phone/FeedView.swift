import SwiftUI
import PhotosUI
import AVKit

// Лента сообщества (перенос /community): посты, лайки, комментарии, жалобы, блокировки.

struct FeedAuthor: Decodable, Hashable { let id: String, name: String }
struct FeedMedia: Decodable, Identifiable, Hashable { let id: String, kind: String, url: String, posterUrl: String? }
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
    let workout: FeedWorkout?
}
struct FeedWorkout: Decodable, Hashable {
    struct Exercise: Decodable, Hashable { let name: String, sets: Int, reps: Int }
    let title: String
    let durationSec: Int
    let kcal: Int?, hrAvg: Int?, hrMax: Int?
    let totalReps: Int
    let exercises: [Exercise]
}

/// Результаты тренировки в посте.
struct FeedWorkoutCard: View {
    let w: FeedWorkout
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(w.title.isEmpty ? tr("Тренировка") : w.title).font(.headline)
            HStack(spacing: 16) {
                stat(String(format: "%d:%02d", w.durationSec / 60, w.durationSec % 60), tr("время"))
                stat("\(w.totalReps)", tr("повторов всего"))
                if let k = w.kcal { stat("\(k)", tr("ккал")) }
                if let a = w.hrAvg { stat("\(a)", tr("пульс")) }
            }
            ForEach(w.exercises, id: \.self) { e in
                HStack { Text(e.name); Spacer(); Text(e.reps > 0 ? "\(e.reps)" : tf("%@ подх.", e.sets)).monospacedDigit().foregroundStyle(T.textSecondary) }.font(.subheadline)
            }
        }.foregroundStyle(T.text).accessibilityElement(children: .combine).accessibilityIdentifier("post-workout")
    }
    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.display(24))
            Text(label).font(.caption2).foregroundStyle(T.textSecondary)
        }
    }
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
    func createPost(text: String, video: String, friends: Bool, media: [Data] = []) async throws {
        let b: [String: Any] = ["content": text, "videoUrl": video, "visibility": friends ? "FRIENDS" : "PUBLIC", "media": media.compactMap { try? JSONSerialization.jsonObject(with: $0) }]
        _ = try await send("POST", "v1/posts", body: try JSONSerialization.data(withJSONObject: b))
    }
    /// Загрузка фото или видео: тело формы собирается во временном файле, чтобы не держать видео в памяти.
    /// Возвращает JSON вложения — его же передаём в createPost.
    func upload(file: URL, mime: String) async throws -> Data {
        let boundary = "turnik-\(UUID().uuidString)"
        let body = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".multipart")
        defer { try? FileManager.default.removeItem(at: body) }
        FileManager.default.createFile(atPath: body.path, contents: nil)
        let out = try FileHandle(forWritingTo: body), src = try FileHandle(forReadingFrom: file)
        try out.write(contentsOf: Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(file.lastPathComponent)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
        while let chunk = try src.read(upToCount: 1 << 20), !chunk.isEmpty { try out.write(contentsOf: chunk) }
        try out.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
        try out.close(); try src.close()
        var r = URLRequest(url: URL(string: "v1/uploads", relativeTo: base)!.absoluteURL)
        r.httpMethod = "POST"; r.timeoutInterval = 600
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let t = TokenStore.token { r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization") }
        r.setValue(AppLang.code, forHTTPHeaderField: "X-Locale")
        let (d, resp) = try await URLSession.shared.upload(for: r, fromFile: body)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["error"] as? String ?? "HTTP \(code)"
            throw APIError(status: code, message: msg)
        }
        return d
    }
    func deletePost(_ id: String) async throws { _ = try await send("DELETE", "v1/posts/\(id)", body: nil) }
    func likePost(_ id: String) async throws -> (Bool, Int) {
        let r = try JSONDecoder().decode(LikeReply.self, from: try await send("POST", "v1/posts/\(id)/like", body: nil)); return (r.liked, r.likesCount)
    }
    func reportPost(_ id: String) async throws { _ = try await send("POST", "v1/posts/\(id)/report", body: try JSONSerialization.data(withJSONObject: ["reason": tr("жалоба из приложения")])) }
    func viewPost(_ id: String) async { _ = try? await send("POST", "v1/posts/\(id)/view", body: nil) }
    func blockUser(_ id: String) async throws { _ = try await send("PUT", "v1/users/\(id)/block", body: nil) }
    func comments(_ id: String) async throws -> [FeedComment] { try feedDecoder.decode(CommentsReply.self, from: try await get("v1/posts/\(id)/comments")).comments }
    func addComment(_ id: String, _ text: String) async throws { _ = try await send("POST", "v1/posts/\(id)/comments", body: try JSONSerialization.data(withJSONObject: ["content": text])) }
    func deleteComment(_ id: String, _ cid: String) async throws { _ = try await send("DELETE", "v1/posts/\(id)/comments/\(cid)", body: nil) }
}

private func postTag(_ p: FeedPost) -> String { String((p.content ?? p.id).prefix(24)) }

private func ago(_ d: Date) -> String {
    let f = RelativeDateTimeFormatter(); f.locale = AppLang.locale; f.unitsStyle = .short
    return f.localizedString(for: d, relativeTo: Date())
}

/// Видео из библиотеки: копируем во временный файл, не читая в память.
struct PickedVideo: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let dst = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
            try FileManager.default.copyItem(at: received.file, to: dst)
            return PickedVideo(url: dst)
        }
    }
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
    @State private var asking: Ask?
    @State private var reported = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var attachments: [Data] = []
    @State private var uploading = false
    @ObservedObject private var connection = Connection.shared

    var body: some View {
        NavigationStack {
            List {
                VStack(spacing: 14) {
                    TabHeader(title: tr("Сообщество"))
                    SegBar(options: [("all", tr("Все")), ("friends", tr("Друзья"))], selected: tab, idPrefix: "feed-tabs") { tab = $0 }
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
                composer
                if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear).accessibilityIdentifier("feed-error") }
                ForEach(posts) { p in postRow(p) }
                if loaded && posts.isEmpty && error.isEmpty { Text(tr("Пока здесь тихо. Будь первым!")).foregroundStyle(T.textSecondary).frame(maxWidth: .infinity).listRowBackground(Color.clear).accessibilityIdentifier("feed-empty") }
            }
            .scrollContentBackground(.hidden).background(T.bg.ignoresSafeArea())
            .navigationTitle(tr("Сообщество")).toolbar(.hidden, for: .navigationBar)
            .listSectionSpacing(10)
            .refreshable { await load() }
            .task(id: tab) { await load() }
            .onReceive(NotificationCenter.default.publisher(for: .turnikBackOnline)) { _ in Task { await load() } }
            .onChange(of: picked) { _, items in Task { await upload(items) } }
            .confirmationDialog(askTitle, isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible) {
                Button({ if case .block = asking { tr("Заблокировать") } else { tr("Удалить") } }(), role: .destructive) { confirmAsk() }.accessibilityIdentifier("feed-ask-ok")
                Button(tr("Отмена"), role: .cancel) {}
            }
            .alert(tr("Жалоба отправлена"), isPresented: $reported) { Button(tr("Готово")) {} }
            .sheet(item: $commenting) { p in CommentsSheet(post: p) { Task { await load() } } }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(tr("Чем поделишься? Расскажи о тренировке…"), text: $text, axis: .vertical).lineLimit(2...5).accessibilityIdentifier("feed-text")
            TextField(tr("Ссылка на ролик (Instagram или YouTube)"), text: $video).textInputAutocapitalization(.never).autocorrectionDisabled().font(.footnote).accessibilityIdentifier("feed-video")
            HStack {
                PhotosPicker(selection: $picked, maxSelectionCount: 4, matching: .any(of: [.images, .videos])) {
                    Label(tr("Фото или видео"), systemImage: "photo.on.rectangle").font(.footnote).frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityIdentifier("feed-attach")
                if !attachments.isEmpty { Text(tf("Вложений: %@", attachments.count)).font(.footnote).foregroundStyle(T.textSecondary).accessibilityIdentifier("feed-attach-count") }
                if uploading { ProgressView().accessibilityIdentifier("feed-uploading") }
                if !attachments.isEmpty { Button { attachments = []; picked = [] } label: { Text(tr("Убрать")).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }.font(.footnote).buttonStyle(.borderless).accessibilityIdentifier("feed-attach-clear") }
            }
            HStack {
                Toggle(tr("Только друзьям"), isOn: $friendsOnly).font(.footnote).accessibilityIdentifier("feed-friends")
                Button { Task { await send() } } label: {
                    Text(tr("Опубликовать")).font(.system(size: 14, weight: .heavy)).foregroundStyle(T.onAccent).padding(.horizontal, 18).frame(minHeight: 44).background(T.accent, in: Capsule())
                }.buttonStyle(.borderless)
                    .disabled(connection.offline || sending || uploading || (text.trimmingCharacters(in: .whitespaces).isEmpty && video.trimmingCharacters(in: .whitespaces).isEmpty && attachments.isEmpty)).accessibilityIdentifier("feed-send")
            }
        }.padding(.vertical, 4).listRowBackground(T.surface)
    }

    private enum Ask { case delete(FeedPost), block(FeedPost) }
    private var askTitle: String {
        switch asking { case .delete: tr("Удалить публикацию?"); case .block(let p): tf("Заблокировать: %@?", p.author.name); case nil: "" }
    }
    private func confirmAsk() {
        guard let a = asking else { return }
        Task { await run { switch a { case .delete(let p): try await API.shared.deletePost(p.id); case .block(let p): try await API.shared.blockUser(p.author.id) } } }
    }

    private func postRow(_ p: FeedPost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(String(p.author.name.prefix(1)).uppercased()).font(.system(size: 15, weight: .heavy)).frame(width: 40, height: 40).background(T.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.author.name).font(.system(size: 15, weight: .bold)).foregroundStyle(T.text)
                    Text(ago(p.createdAt)).font(.caption).foregroundStyle(T.textSecondary)
                }
                Spacer()
                Menu {
                    if p.isMine { Button(tr("Удалить"), role: .destructive) { asking = .delete(p) } }
                    else {
                        Button(tr("Пожаловаться")) { Task { await run { try await API.shared.reportPost(p.id); reported = true } } }
                        Button(tr("Заблокировать автора"), role: .destructive) { asking = .block(p) }
                    }
                } label: { Image(systemName: "ellipsis").foregroundStyle(T.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityIdentifier("post-menu-\(postTag(p))")
            }
            if let c = p.content, !c.isEmpty { Text(c).font(.system(size: 15)).foregroundStyle(T.text).accessibilityIdentifier("post-text-\(postTag(p))") }
            if let w = p.workout { FeedWorkoutCard(w: w).padding(12).frame(maxWidth: .infinity, alignment: .leading).designCard(radius: 14, fill: T.bg) }
            ForEach(p.media) { m in
                if m.kind == "PHOTO", let u = URL(string: m.url, relativeTo: API.shared.base) {
                    AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Rectangle().fill(T.border) }
                        .frame(maxWidth: .infinity).frame(height: 220).clipped().clipShape(RoundedRectangle(cornerRadius: 10))
                        .accessibilityIdentifier("post-photo-\(postTag(p))")
                } else if m.kind == "VIDEO", let u = URL(string: m.url, relativeTo: API.shared.base) {
                    VideoPlayer(player: AVPlayer(url: u)).frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 10))
                        .accessibilityIdentifier("post-video-\(postTag(p))")
                }
            }
            if let e = p.videoEmbed, let u = URL(string: e.src) {
                EmbedWeb(url: u, instagram: e.kind == "instagram").frame(height: e.vertical ? 420 : 200).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            if p.visibility == "PRIVATE" { Text(tr("Только я")).font(.caption.weight(.bold)).foregroundStyle(T.textSecondary) }
            if p.visibility == "FRIENDS" { Text(tr("Только друзьям")).font(.caption.weight(.bold)).foregroundStyle(T.textSecondary) }
            HStack(spacing: 18) {
                Button { Task { await like(p) } } label: { Label("\(p.likesCount)", systemImage: p.likedByMe ? "heart.fill" : "heart").foregroundStyle(p.likedByMe ? T.accent : T.textSecondary).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.borderless).disabled(connection.offline).accessibilityIdentifier("post-like-\(postTag(p))")
                Button { commenting = p } label: { Label("\(p.commentsCount)", systemImage: "bubble.left").foregroundStyle(T.textSecondary).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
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
        do { try await f(); await load() } catch { self.error = errorText(error) }
    }
    private func send() async {
        sending = true; defer { sending = false }
        do { try await API.shared.createPost(text: text, video: video, friends: friendsOnly, media: attachments); text = ""; video = ""; friendsOnly = false; attachments = []; picked = []; await load() } catch { self.error = errorText(error) }
    }
    /// Выбранные в библиотеке файлы сразу уходят на сервер; в пост попадают готовые вложения.
    private func upload(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        uploading = true; error = ""; attachments = []
        defer { uploading = false }
        for item in items {
            var tmp: URL?
            defer { if let t = tmp { try? FileManager.default.removeItem(at: t) } }
            do {
                if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }), let v = try await item.loadTransferable(type: PickedVideo.self) {
                    tmp = v.url
                    attachments.append(try await API.shared.upload(file: v.url, mime: "video/quicktime"))
                } else if let d = try await item.loadTransferable(type: Data.self) {
                    let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
                    try d.write(to: u); tmp = u
                    attachments.append(try await API.shared.upload(file: u, mime: "image/jpeg"))
                }
            } catch { self.error = errorText(error); break }
        }
        if attachments.isEmpty && error.isEmpty { error = tr("Не удалось прочитать выбранный файл") }
    }
    private func like(_ p: FeedPost) async {
        guard let i = posts.firstIndex(where: { $0.id == p.id }) else { return }
        do { let (liked, n) = try await API.shared.likePost(p.id); posts[i].likedByMe = liked; posts[i].likesCount = n; error = "" } catch { self.error = errorText(error) }
    }
}

struct CommentsSheet: View {
    let post: FeedPost
    var onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var items: [FeedComment] = []
    @State private var text = ""
    @State private var error = ""
    @ObservedObject private var connection = Connection.shared

    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { c in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.author.name).font(.system(size: 13, weight: .bold)).foregroundStyle(T.text)
                            Text(c.content).font(.system(size: 15)).foregroundStyle(T.text).accessibilityIdentifier("comment-\(c.content)")
                        }
                        Spacer()
                        if c.isMine { Button { removing = c } label: { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityLabel(tr("Удалить комментарий")).buttonStyle(.borderless).accessibilityIdentifier("comment-del-\(c.content)") }
                    }.listRowBackground(T.surface)
                }
                if items.isEmpty && error.isEmpty { Text(tr("Комментариев пока нет.")).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("comments-empty") }
                if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear) }
                HStack {
                    TextField(tr("Написать комментарий"), text: $text).accessibilityIdentifier("comment-text")
                    Button(tr("Отправить")) { Task { let t = text; await run { try await API.shared.addComment(post.id, t); text = "" } } }
                        .disabled(connection.offline || text.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("comment-send")
                }.listRowBackground(T.surface)
            }
            .scrollContentBackground(.hidden).background(T.bg).navigationTitle(tr("Комментарии")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("comments-close") } }
            .confirmationDialog(tr("Удалить комментарий?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { c in
                Button(tr("Удалить"), role: .destructive) { Task { await run { try await API.shared.deleteComment(post.id, c.id) } } }.accessibilityIdentifier("comment-del-ok")
                Button(tr("Отмена"), role: .cancel) {}
            } message: { c in Text(c.content) }
            .task { await load() }
        }
    }
    @State private var removing: FeedComment?

    private func load() async { do { items = try await API.shared.comments(post.id); error = "" } catch { self.error = error.localizedDescription } }
    private func run(_ f: () async throws -> Void) async { do { try await f(); await load(); onChange() } catch { self.error = errorText(error) } }
}
