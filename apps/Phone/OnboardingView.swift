import SwiftUI

// Анкета подбора программы (старое /onboarding): вопросы приходят с сервера (GET /v1/onboarding/questions),
// ответы уходят одним запросом (POST /v1/onboarding), в ответе — советы и подобранные тренировки.

struct OnbOption: Decodable, Hashable { let value: String; let label: String; let desc: String? }
struct OnbQuestion: Decodable, Identifiable, Hashable {
    let key: String; let step: String; let title: String; let subtitle: String?
    let type: String; let options: [OnbOption]?; let unit: String?; let placeholder: String?
    var id: String { key }
}
struct OnbWorkout: Decodable, Identifiable, Hashable {
    let id: String; let title: String; let difficulty: Int; let minutes: Int; let exercises: Int; let category: String; let estimatedCalories: Int?
}
struct OnbResult: Decodable { let advice: [String]; let workouts: [OnbWorkout] }

extension API {
    func onboardingQuestions() async throws -> [OnbQuestion] {
        struct R: Decodable { let questions: [OnbQuestion] }
        return try JSONDecoder().decode(R.self, from: try await get("v1/onboarding/questions")).questions
    }
    func submitOnboarding(_ json: Data) async throws -> OnbResult {
        try JSONDecoder().decode(OnbResult.self, from: try await send("POST", "v1/onboarding", body: json))
    }
}

struct OnboardingView: View {
    let m: Model
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var qs: [OnbQuestion] = []
    @State private var i = 0
    @State private var single: [String: String] = [:]
    @State private var multi: [String: Set<String>] = [:]
    @State private var text: [String: String] = [:]
    @State private var birth = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var birthSet = false
    @State private var result: OnbResult?
    @State private var opened: CardTarget?
    @State private var error = ""
    @State private var busy = false

    private var q: OnbQuestion? { qs.indices.contains(i) ? qs[i] : nil }

    var body: some View {
        NavigationStack {
            ZStack {
                T.bg.ignoresSafeArea()
                if let result { resultView(result) }
                else if let q { questionView(q) }
                else if error.isEmpty { ProgressView() }
                else { Text(error).foregroundStyle(.red).padding() }
            }
            .navigationTitle(result == nil ? tr("Подбор программы") : tr("Ваша программа")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть")) { dismiss(); if result != nil { onDone() } }.accessibilityIdentifier("onb-close") } }
            .task { if qs.isEmpty { do { qs = try await API.shared.onboardingQuestions() } catch { self.error = error.localizedDescription } } }
        }
    }

    private func questionView(_ q: OnbQuestion) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ProgressView(value: Double(i + 1), total: Double(qs.count)).tint(T.accent)
            Text(tf("%@ · %@ из %@", q.step.uppercased(), i + 1, qs.count)).font(.system(size: 11, weight: .heavy)).tracking(1).foregroundStyle(T.textSecondary).accessibilityIdentifier("onb-step")
            Text(q.title).font(.system(size: 24, weight: .heavy)).accessibilityIdentifier("onb-title")
            if let s = q.subtitle { Text(s).font(.system(size: 14)).foregroundStyle(T.textSecondary) }
            ScrollView { VStack(spacing: 10) { input(q) } }
            if !error.isEmpty { Text(error).foregroundStyle(.red).font(.system(size: 13)) }
            HStack(spacing: 10) {
                if i > 0 { Button { i -= 1; error = "" } label: { Text(tr("Назад")).font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity).frame(height: 50).background(T.surface, in: RoundedRectangle(cornerRadius: 14)) }.accessibilityIdentifier("onb-back") }
                Button { next(q) } label: {
                    Text(i == qs.count - 1 ? tr("Подобрать") : tr("Далее")).font(.system(size: 16, weight: .heavy)).foregroundStyle(T.onAccent).frame(maxWidth: .infinity).frame(height: 50)
                        .background(T.accent, in: RoundedRectangle(cornerRadius: 14))
                }.disabled(busy || !answered(q)).opacity(busy || !answered(q) ? 0.5 : 1).accessibilityIdentifier("onb-next")
            }
        }.padding(16)
    }

    @ViewBuilder private func input(_ q: OnbQuestion) -> some View {
        switch q.type {
        case "single", "multi":
            ForEach(q.options ?? [], id: \.value) { o in
                let on = q.type == "single" ? single[q.key] == o.value : multi[q.key]?.contains(o.value) == true
                Button {
                    if q.type == "single" { single[q.key] = o.value }
                    else { var s = multi[q.key] ?? []; if s.contains(o.value) { s.remove(o.value) } else { s.insert(o.value) }; multi[q.key] = s }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(o.label).font(.system(size: 16, weight: .bold))
                        if let d = o.desc { Text(d).font(.system(size: 13)).foregroundStyle(T.textSecondary).multilineTextAlignment(.leading) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(on ? T.accent.opacity(0.18) : T.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? T.accent : T.border, lineWidth: 1))
                }.buttonStyle(.plain).accessibilityIdentifier("onb-opt-\(o.value)").accessibilityAddTraits(on ? .isSelected : [])
            }
        case "number":
            HStack {
                TextField(q.placeholder ?? "", text: Binding(get: { text[q.key] ?? "" }, set: { text[q.key] = $0 })).keyboardType(.decimalPad)
                    .font(.system(size: 22, weight: .bold)).accessibilityIdentifier("onb-number")
                Text(q.unit ?? "").foregroundStyle(T.textSecondary)
            }.padding(14).background(T.surface, in: RoundedRectangle(cornerRadius: 14))
        default:
            DatePicker("", selection: Binding(get: { birth }, set: { birth = $0; birthSet = true }), in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.wheel).labelsHidden().environment(\.locale, AppLang.locale).accessibilityIdentifier("onb-date")
        }
    }

    private func answered(_ q: OnbQuestion) -> Bool {
        switch q.type {
        case "single": return single[q.key] != nil
        case "multi": return !(multi[q.key] ?? []).isEmpty
        case "number": return Double((text[q.key] ?? "").replacingOccurrences(of: ",", with: ".")) != nil
        default: return true
        }
    }

    private func next(_ q: OnbQuestion) {
        error = ""
        if i < qs.count - 1 { i += 1; return }
        var body: [String: Any] = [:]
        for x in qs {
            switch x.type {
            case "single": if let v = single[x.key] { body[x.key] = v }
            case "multi": if let v = multi[x.key] { body[x.key] = Array(v).sorted() }
            case "number": if let v = Double((text[x.key] ?? "").replacingOccurrences(of: ",", with: ".")) { body[x.key] = v }
            default: let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); body[x.key] = f.string(from: birth)
            }
        }
        guard let json = try? JSONSerialization.data(withJSONObject: body) else { return }
        busy = true
        Task {
            defer { busy = false }
            do { result = try await API.shared.submitOnboarding(json) } catch { self.error = errorText(error) }
        }
    }

    private func resultView(_ r: OnbResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(r.advice, id: \.self) { a in
                    Text(a).font(.system(size: 14)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border, lineWidth: 1))
                }
                Text(tr("ПОДОБРАННЫЕ ТРЕНИРОВКИ")).font(.system(size: 11, weight: .heavy)).tracking(1).foregroundStyle(T.textSecondary)
                if r.workouts.isEmpty { Text(tr("Подходящих тренировок не нашлось")).foregroundStyle(T.textSecondary) }
                ForEach(r.workouts) { w in
                    Button { opened = CardTarget(id: w.id, title: w.title) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(w.title).font(.system(size: 16, weight: .bold))
                        Text(tf("%@ · %@ мин · %@ упр.", w.category, w.minutes, w.exercises) + (w.estimatedCalories.map { tf(" · ~%@ ккал", $0) } ?? "")).font(.system(size: 12)).foregroundStyle(T.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border, lineWidth: 1))
                    }.buttonStyle(.plain).accessibilityIdentifier("onb-workout")
                }
            }.padding(16)
        }.accessibilityIdentifier("onb-result")
        .sheet(item: $opened) { WorkoutCardView(target: $0, m: m) }
    }
}
