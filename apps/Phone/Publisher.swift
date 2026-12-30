import SwiftUI
import PhotosUI
import UIKit

/// Публикация тренировки в ленту (по образцу MapMyRide). Черновик живёт на диске: нет связи или тренировка
/// ещё не доехала до сервера — пост уйдёт сам, как только сможет.
@MainActor
final class Publisher: ObservableObject {
    static let shared = Publisher()

    struct Draft: Codable {
        var visibility: String
        var media: Data?
        var wanted = false
        var sent = false
    }

    static let autoKey = "publishAuto", visibilityKey = "publishVisibility"
    static var auto: Bool { UserDefaults.standard.object(forKey: autoKey) as? Bool ?? true }
    static var defaultVisibility: String { UserDefaults.standard.string(forKey: visibilityKey) ?? "FRIENDS" }

    @Published private(set) var drafts: [String: Draft]
    @Published private(set) var notes: [String: String] = [:]
    private var busy = false
    /// Тренировка с открытым итогом: пока не нажали «Готово», сама в ленту не уходит.
    var holding: UUID? { didSet { if oldValue != holding { objectWillChange.send(); if oldValue != nil { flush(now: true) } } } }
    /// Нажали «Опубликовать» прямо на итоге — эту отправляем, не дожидаясь «Готово».
    private var released: Set<UUID> = []
    func isHeld(_ w: UUID) -> Bool { holding == w && !released.contains(w) }
    private var lastTry = Date.distantPast

    private init() {
        drafts = UserDefaults.standard.data(forKey: "publishDrafts").flatMap { try? JSONDecoder().decode([String: Draft].self, from: $0) } ?? [:]
    }

    func draft(_ w: UUID) -> Draft { drafts[w.uuidString] ?? Draft(visibility: Self.defaultVisibility) }

    private func save(_ w: String, _ d: Draft) {
        drafts[w] = d
        UserDefaults.standard.set(try? JSONEncoder().encode(drafts), forKey: "publishDrafts")
    }

    /// Результат тренировки принят сервером.
    func submitted(_ w: UUID) {
        var d = draft(w)
        if Self.auto && !d.sent { d.wanted = true; save(w.uuidString, d) }
        flush(now: true)
    }

    /// Запись уже на сервере (открыли сделанную тренировку): публикация и её видимость — как там.
    func known(_ w: UUID, visibility: String) {
        UserDefaults.standard.set(true, forKey: "submitted.\(w.uuidString)")
        guard drafts[w.uuidString] == nil, !visibility.isEmpty else { return }
        save(w.uuidString, Draft(visibility: visibility, sent: true))
    }

    /// Выбрал видимость или добавил фото: меняется черновик. Уже опубликованное отправляется заново.
    func change(_ w: UUID, visibility: String? = nil, media: Data? = nil) {
        var d = draft(w)
        if let visibility { d.visibility = visibility }
        if let media { d.media = media }
        if d.sent { d.wanted = true; d.sent = false }
        save(w.uuidString, d)
        flush(now: true)
    }

    /// Нажал «Опубликовать».
    func publish(_ w: UUID) {
        released.insert(w)
        var d = draft(w)
        d.wanted = true; d.sent = false
        save(w.uuidString, d)
        flush(now: true)
    }

    func flush(now: Bool = false) {
        guard !busy, now || Date().timeIntervalSince(lastTry) > 20 else { return }
        let held = holding.flatMap { isHeld($0) ? $0.uuidString : nil }
        let todo = drafts.filter { $0.value.wanted && !$0.value.sent && $0.key != held && UserDefaults.standard.bool(forKey: "submitted.\($0.key)") }
        guard !todo.isEmpty else { return }
        busy = true; lastTry = Date()
        Task {
            defer { busy = false }
            for (w, d) in todo {
                do {
                    try await API.shared.shareWorkout(clientKey: w, visibility: d.visibility, media: d.media)
                    var done = draft(UUID(uuidString: w)!)
                    // Пока шёл запрос, человек мог передумать — тогда отправим ещё раз.
                    done.sent = done.visibility == d.visibility && done.media == d.media
                    save(w, done); notes[w] = nil
                } catch let e as APIError where e.status == 422 {
                    var bad = d; bad.wanted = false; save(w, bad); notes[w] = e.message
                } catch let e as APIError where e.status == 405 {
                    notes[w] = tr("сервер ещё не обновлён")   // повторим позже
                } catch { notes[w] = loadText(error) }
            }
        }
    }
}

extension API {
    func shareWorkout(clientKey: String, visibility: String, media: Data?) async throws {
        var b: [String: Any] = ["clientKey": clientKey, "visibility": visibility]
        if let media, let m = try? JSONSerialization.jsonObject(with: media) { b["media"] = [m] }
        _ = try await send("POST", "v1/posts/workout", body: try JSONSerialization.data(withJSONObject: b))
    }
}

/// Настройки публикации: на итоге тренировки и в профиле.
struct PublishDefaults: View {
    @AppStorage(Publisher.autoKey) private var auto = true
    @AppStorage(Publisher.visibilityKey) private var visibility = "FRIENDS"
    var body: some View {
        Toggle(tr("Публиковать тренировки в ленте"), isOn: $auto).accessibilityIdentifier("publish-auto")
        if auto {
            HStack {
                Text(tr("Кто видит по умолчанию"))
                Spacer()
                Picker(tr("Кто видит по умолчанию"), selection: $visibility) { VisibilityOptions() }.labelsHidden().accessibilityIdentifier("publish-default")
            }
        }
    }
}

struct VisibilityOptions: View {
    var body: some View {
        Text(tr("Все")).tag("PUBLIC")
        Text(tr("Друзья")).tag("FRIENDS")
        Text(tr("Только я")).tag("PRIVATE")
    }
}

/// Блок на итоге: кто видит, фото сразу после тренировки, состояние публикации.
struct PublishBlock: View {
    let workout: UUID
    @ObservedObject private var p = Publisher.shared
    @State private var picked: PhotosPickerItem?
    @State private var camera = false
    @State private var uploading = false
    @State private var preview: UIImage?
    @State private var failure = ""

    var body: some View {
        let d = p.draft(workout)
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Лента")).font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
            Picker(tr("Кто видит"), selection: Binding(get: { d.visibility }, set: { p.change(workout, visibility: $0) })) { VisibilityOptions() }.pickerStyle(.segmented).accessibilityIdentifier("publish-visibility")
            if let preview {
                Image(uiImage: preview).resizable().scaledToFill().frame(maxWidth: .infinity).frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityLabel(tr("Фото тренировки"))
            }
            HStack(spacing: 10) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { camera = true } label: { Label(tr("Снять фото"), systemImage: "camera").frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(.bordered).accessibilityIdentifier("publish-camera")
                }
                PhotosPicker(selection: $picked, matching: .images) { Label(tr("Из библиотеки"), systemImage: "photo").frame(maxWidth: .infinity, minHeight: 44) }
                    .buttonStyle(.bordered).accessibilityIdentifier("publish-photo")
            }.disabled(uploading)
            if uploading { ProgressView() }
            else if !failure.isEmpty { Text(failure).font(.footnote).foregroundStyle(T.accentText) }
            else if let n = p.notes[workout.uuidString] { Text(tf("В ленту не ушло: %@", n)).font(.footnote).foregroundStyle(T.accentText) }
            else if d.sent { Label(tr("Опубликовано"), systemImage: "checkmark.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(.green).accessibilityIdentifier("publish-done") }
            else if p.isHeld(workout), d.wanted || Publisher.auto { Text(tr("Опубликуем после «Готово».")).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("publish-after-done") }
            else if d.wanted { Text(tr("Опубликуем, как только тренировка сохранится на сервере.")).font(.footnote).foregroundStyle(.secondary) }
            else { Button { p.publish(workout) } label: { Label(tr("Опубликовать"), systemImage: "paperplane").frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.borderedProminent).tint(T.accent).accessibilityIdentifier("publish-now") }
            PublishDefaults().font(.footnote)
        }
        .onChange(of: picked) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                await attach(image)
            }
        }
        .fullScreenCover(isPresented: $camera) { CameraPicker { image in Task { await attach(image) } }.ignoresSafeArea() }
    }

    private func attach(_ image: UIImage) async {
        uploading = true; failure = ""; preview = image
        defer { uploading = false }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            guard let jpeg = image.jpegData(compressionQuality: 0.85) else { return }
            try jpeg.write(to: url)
            p.change(workout, media: try await API.shared.upload(file: url, mime: "image/jpeg"))
        } catch { failure = loadText(error); preview = nil }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onShot: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let i = info[.originalImage] as? UIImage { parent.onShot(i) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
