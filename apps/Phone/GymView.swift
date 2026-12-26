import SwiftUI

// «Мои площадки» (перенос /gym): зал или площадка с отмеченными снарядами; активная — фильтр при подборе упражнений.

struct GymPlace: Decodable, Identifiable, Hashable {
    let id: String, name: String, kind: String
    let isActive: Bool
    let exerciseIds: [String]
}
struct GymMachine: Decodable, Identifiable, Hashable {
    let id: String, name: String, muscleGroup: String
    let equip: [String]
    let street: Bool
}
private struct PlacesReply: Decodable { let places: [GymPlace] }

extension API {
    func gyms() async throws -> [GymPlace] { try JSONDecoder().decode(PlacesReply.self, from: try await get("v1/gyms")).places }
    func gymMachines() async throws -> [GymMachine] { try JSONDecoder().decode([GymMachine].self, from: try await get("v1/gyms/machines")) }
    func saveGym(id: String?, name: String, kind: String, ids: [String]) async throws {
        var b: [String: Any] = ["name": name, "kind": kind, "exerciseIds": ids]
        if let id { b["id"] = id; b["isActive"] = false }
        _ = try await send("PUT", "v1/gyms", body: try JSONSerialization.data(withJSONObject: b))
    }
    func activateGym(_ id: String?) async throws {
        _ = try await send("PUT", "v1/gyms/active", body: try JSONSerialization.data(withJSONObject: ["id": id as Any? ?? NSNull()]))
    }
    func deleteGym(_ id: String) async throws { _ = try await send("DELETE", "v1/gyms/\(id)", body: nil) }
}

struct GymView: View {
    @State private var places: [GymPlace] = []
    @State private var machines: [GymMachine] = []
    @State private var loaded = false
    @State private var error = ""
    @State private var editing: EditTarget?

    struct EditTarget: Identifiable { let id = UUID(); let place: GymPlace?; let kind: String }

    @State private var removing: GymPlace?
    var body: some View {
        List {
            Text(tr("Зал, турники во дворе, площадка в парке — у каждого места свой набор. Отметь, что там есть: при подборе упражнений можно оставить только то, что доступно на активной площадке."))
                .font(.footnote).foregroundStyle(T.textSecondary).listRowBackground(Color.clear)
            if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear).accessibilityIdentifier("gym-error") }
            ForEach(places) { p in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(p.name).font(.system(size: 17, weight: .heavy)).foregroundStyle(T.text)
                            Text("\(p.kind == "STREET" ? tr("площадка") : tr("зал")) · \(p.exerciseIds.count) \(plural(p.exerciseIds.count, tr("снаряд"), tr("снаряда"), tr("снарядов")))").font(.caption).foregroundStyle(T.textSecondary)
                        }
                        Spacer()
                        Button { editing = EditTarget(place: p, kind: p.kind) } label: { pill(tr("Изменить")) }.buttonStyle(.borderless).accessibilityIdentifier("gym-edit-\(p.name)")
                        Button(role: .destructive) { removing = p } label: { Image(systemName: "trash").padding(8).background(T.surface, in: Circle()).overlay(Circle().stroke(T.border)) }.buttonStyle(.borderless).accessibilityIdentifier("gym-del-\(p.name)")
                    }
                    if p.isActive {
                        Text(tr("Сейчас занимаюсь здесь")).font(.system(size: 13, weight: .heavy)).foregroundStyle(T.accent).accessibilityIdentifier("gym-active-\(p.name)")
                    } else {
                        Button { Task { await run { try await API.shared.activateGym(p.id) } } } label: { pill(tr("Занимаюсь здесь")).frame(maxWidth: .infinity) }.buttonStyle(.borderless).accessibilityIdentifier("gym-use-\(p.name)")
                    }
                }.padding(.vertical, 4).listRowBackground(T.surface).overlay(alignment: .leading) { if p.isActive { Rectangle().fill(T.accent).frame(width: 3).padding(.leading, -20) } }
            }
            if loaded && places.isEmpty && error.isEmpty { Text(tr("Площадок пока нет.")).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("gym-empty") }
            HStack(spacing: 10) {
                Button { editing = EditTarget(place: nil, kind: "GYM") } label: { pill(tr("+ Зал")).frame(maxWidth: .infinity) }.buttonStyle(.borderless).accessibilityIdentifier("gym-new-GYM")
                Button { editing = EditTarget(place: nil, kind: "STREET") } label: { pill(tr("+ Площадка")).frame(maxWidth: .infinity) }.buttonStyle(.borderless).accessibilityIdentifier("gym-new-STREET")
            }.listRowBackground(Color.clear)
        }
        .scrollContentBackground(.hidden).background(T.bg).navigationTitle(tr("Мои площадки")).navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(tr("Удалить площадку?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { p in
            Button(tr("Удалить"), role: .destructive) { Task { await run { try await API.shared.deleteGym(p.id) } } }.accessibilityIdentifier("gym-del-ok")
            Button(tr("Отмена"), role: .cancel) {}
        } message: { p in Text(p.name) }
        .task { await load() }
        .sheet(item: $editing) { t in GymEditView(place: t.place, kind: t.kind, machines: machines) { Task { await load() } } }
    }

    private func pill(_ t: String) -> some View {
        Text(t).font(.system(size: 13, weight: .bold)).padding(.horizontal, 12).padding(.vertical, 8)
            .background(T.surface, in: Capsule()).overlay(Capsule().stroke(T.border)).foregroundStyle(T.accent)
    }

    private func load() async {
        do { places = try await API.shared.gyms(); machines = try await API.shared.gymMachines(); error = "" } catch { self.error = error.localizedDescription }
        loaded = true
    }
    private func run(_ f: () async throws -> Void) async {
        do { try await f(); await load() } catch { self.error = errorText(error) }
    }
}

struct GymEditView: View {
    let place: GymPlace?
    let kind: String
    let machines: [GymMachine]
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var picked: Set<String> = []
    @State private var q = ""
    @State private var saving = false
    @State private var error = ""

    private static let order = ["CHEST", "BACK", "SHOULDERS", "ARMS", "CORE", "LEGS", "FULL_BODY", "CARDIO_GROUP"]
    private var visible: [GymMachine] {
        let t = q.trimmingCharacters(in: .whitespaces).lowercased()
        return machines.filter { $0.street == (kind == "STREET") && (t.isEmpty || $0.name.lowercased().contains(t)) }
    }
    private var groups: [(String, [GymMachine])] {
        let by = Dictionary(grouping: visible, by: { $0.muscleGroup })
        return (Self.order + by.keys.filter { !Self.order.contains($0) }.sorted()).compactMap { k in by[k].map { (ExLabels.muscle(k), $0) } }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(tr("Название")) { TextField(kind == "STREET" ? tr("Например, двор у дома") : tr("Например, мой зал"), text: $name).accessibilityIdentifier("gym-name") }
                Section { TextField(tr("Поиск"), text: $q).accessibilityIdentifier("gym-search") }
                ForEach(groups, id: \.0) { g in
                    Section(g.0) {
                        ForEach(g.1) { m in
                            Toggle(m.name, isOn: Binding(get: { picked.contains(m.id) }, set: { on in if on { picked.insert(m.id) } else { picked.remove(m.id) } }))
                                .accessibilityIdentifier("gm-\(m.name)")
                        }
                    }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("gym-save-error") }
            }
            .navigationTitle(place == nil ? (kind == "STREET" ? tr("Новая площадка") : tr("Новый зал")) : tr("Правка места")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Отмена")) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button(tr("Сохранить")) { Task { await save() } }.disabled(saving || name.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("gym-save") }
            }
            .onAppear { if let place, name.isEmpty { name = place.name; picked = Set(place.exerciseIds) } }
        }
    }

    private func save() async {
        saving = true; defer { saving = false }
        do { try await API.shared.saveGym(id: place?.id, name: name, kind: kind, ids: Array(picked)); onSaved(); dismiss() } catch { self.error = errorText(error) }
    }
}
