import SwiftUI

/// Подключения: часы, весы, пульсометры и другие устройства (экран из «Профиль → Подключения»).
/// Строка спокойная — «Часы (модель)»; удаляется устройство только из своей карточки и с подтверждением.
struct DeviceItem: Decodable, Identifiable, Equatable {
    let id: String
    let kind: String
    var name: String
    let source: String
    let lastSeenAt: Date?

    var kindTitle: String { DeviceKinds.title(kind) }
}

enum DeviceKinds {
    /// Что выбирают при добавлении: тип, затем модель (подсказки по маркам).
    static var types: [(key: String, title: String, example: String, brands: [String])] { [
        ("WATCH", tr("Часы"), "Garmin Forerunner 265", ["Apple Watch", "Garmin", "Polar", "Xiaomi / Amazfit", "Huawei", "Samsung Galaxy Watch", "Fitbit", "Suunto", "Coros", "Whoop"]),
        ("SCALE", tr("Весы"), "Xiaomi Mi Smart Scale 2", ["Xiaomi", "Withings", "Garmin Index", "Renpho", "Huawei", "Tanita"]),
        ("HR_STRAP", tr("Пульсометр"), "Polar H10", ["Polar", "Garmin", "Wahoo", "Coospo", "Magene"]),
        ("OTHER", tr("Другое"), tr("Что это за устройство и модель"), []),
    ] }
    static func title(_ k: String) -> String {
        switch k { case "APPLE_WATCH", "WATCH": return tr("Часы"); case "HR_STRAP": return tr("Пульсометр"); case "SCALE": return tr("Весы"); default: return tr("Устройство") }
    }
    static func sourceTitle(_ s: String) -> String {
        switch s { case "WATCH_APP": return tr("Найдено приложением на часах"); case "HEALTH": return tr("Найдено в «Здоровье»"); default: return tr("Добавлено вручную") }
    }
}

extension API {
    private static var dec: JSONDecoder {
        let d = JSONDecoder(); d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let v = f.date(from: s) { return v }
            f.formatOptions = [.withInternetDateTime]
            if let v = f.date(from: s) { return v }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: s))
        }
        return d
    }
    func devices() async throws -> [DeviceItem] {
        struct R: Decodable { let devices: [DeviceItem] }
        return try Self.dec.decode(R.self, from: try await get("v1/devices")).devices
    }
    func addDevice(kind: String, name: String, source: String = "MANUAL") async throws {
        _ = try await send("POST", "v1/devices", body: try JSONSerialization.data(withJSONObject: ["kind": kind, "name": name, "source": source]))
    }
    func renameDevice(id: String, name: String) async throws {
        _ = try await send("PATCH", "v1/devices/\(id)", body: try JSONSerialization.data(withJSONObject: ["name": name]))
    }
    func deleteDevice(id: String) async throws { _ = try await send("DELETE", "v1/devices/\(id)", body: nil) }
}

struct DevicesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var items: [DeviceItem] = []
    @State private var loaded = false
    @State private var adding = false
    @State private var open: DeviceItem?
    @State private var error = ""

    var body: some View {
        NavigationStack {
            List {
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote).accessibilityIdentifier("devices-error") }
                if loaded && items.isEmpty {
                    Text(tr("Пока ничего не подключено. Добавьте часы, весы или пульсометр — приложение будет знать, чем вы меряете.")).font(.footnote).foregroundStyle(T.textSecondary)
                        .accessibilityIdentifier("devices-empty")
                }
                ForEach(items) { d in
                    Button { open = d } label: {
                        HStack {
                            Text("\(d.kindTitle) (\(d.name))").foregroundStyle(T.text)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(T.textSecondary).font(.footnote)
                        }
                    }.accessibilityIdentifier("device-\(d.id)")
                }.listRowBackground(T.surface)
                Section {
                    Button { adding = true } label: { Label(tr("Добавить устройство"), systemImage: "plus") }.accessibilityIdentifier("device-add")
                        .disabled(items.count >= 10)
                } footer: { if items.count >= 10 { Text(tr("Не больше 10 устройств")) } }.listRowBackground(T.surface)
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Устройства")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("devices-done") } }
            .task { await reload() }
            .sheet(isPresented: $adding) { AddDeviceSheet { await reload() } }
            .sheet(item: $open) { d in DeviceCard(device: d) { await reload() } }
        }
    }

    private func reload() async {
        do { items = try await API.shared.devices(); error = "" } catch { self.error = error.localizedDescription }
        loaded = true
    }
}

private struct AddDeviceSheet: View {
    var done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var type = "WATCH"
    @State private var name = ""
    @State private var error = ""
    @State private var busy = false

    private var current: (key: String, title: String, example: String, brands: [String]) { DeviceKinds.types.first { $0.key == type } ?? DeviceKinds.types[0] }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Что подключаем")) {
                    Picker("", selection: $type) { ForEach(DeviceKinds.types, id: \.key) { Text($0.title).tag($0.key) } }
                        .pickerStyle(.segmented).accessibilityIdentifier("device-type")
                }
                Section(tr("Модель")) {
                    TextField(current.example, text: $name).accessibilityIdentifier("device-name")
                    if !current.brands.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(current.brands, id: \.self) { b in
                                Button(b) { name = b }.buttonStyle(.bordered).font(.footnote)
                            }
                        }
                    }
                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote) }
                }
            }
            .navigationTitle(tr("Новое устройство")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Добавить")) { Task { await save() } }.disabled(busy || name.trimmingCharacters(in: .whitespaces).count < 2).accessibilityIdentifier("device-save")
                }
            }
        }.presentationDetents([.medium, .large])
    }

    private func save() async {
        busy = true; defer { busy = false }
        do { try await API.shared.addDevice(kind: type, name: name); await done(); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}

private struct DeviceCard: View {
    let device: DeviceItem
    var done: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var ask = false
    @State private var error = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(device.kindTitle) {
                    TextField(tr("Модель"), text: $name).accessibilityIdentifier("device-rename")
                    LabeledContent(tr("Как найдено"), value: DeviceKinds.sourceTitle(device.source))
                    LabeledContent(tr("На связи"), value: device.lastSeenAt.map { $0.formatted(.dateTime.day().month().hour().minute().locale(AppLang.locale)) } ?? "—")
                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote) }
                }
                Section { Button(tr("Удалить подключение"), role: .destructive) { ask = true }.accessibilityIdentifier("device-delete") }
            }
            .navigationTitle(device.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Закрыть")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Сохранить")) { Task { await rename() } }.disabled(name.trimmingCharacters(in: .whitespaces).count < 2 || name == device.name).accessibilityIdentifier("device-rename-save")
                }
            }
            .confirmationDialog(tr("Удалить подключение?"), isPresented: $ask, titleVisibility: .visible) {
                Button(tr("Удалить подключение"), role: .destructive) { Task { await remove() } }.accessibilityIdentifier("device-delete-ok")
                Button(tr("Отмена"), role: .cancel) {}
            }
            .onAppear { name = device.name }
        }.presentationDetents([.medium])
    }

    private func rename() async {
        do { try await API.shared.renameDevice(id: device.id, name: name); await done(); dismiss() } catch { self.error = error.localizedDescription }
    }
    private func remove() async {
        do { try await API.shared.deleteDevice(id: device.id); await done(); dismiss() } catch { self.error = error.localizedDescription }
    }
}
