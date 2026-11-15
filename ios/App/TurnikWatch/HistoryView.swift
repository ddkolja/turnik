import SwiftUI

/// История тренировок на запястье: что делал и когда.
struct HistoryView: View {
    @State private var rows: [HistoryRow] = []
    @State private var loading = true

    var body: some View {
        List {
            if loading {
                HStack(spacing: 8) { ProgressView().scaleEffect(0.7); Text("Загружаю").font(.system(size: 11)).foregroundStyle(T.dim) }
            } else if WatchSession.shared.token == nil {
                NeedPhoneView().listRowBackground(Color.clear)
            } else if rows.isEmpty {
                Text("Пока пусто. Пройди тренировку — она появится здесь.")
                    .font(.system(size: 11)).foregroundStyle(T.dim)
            } else {
                ForEach(rows) { r in
                    NavigationLink(value: r) {
                        HStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 2).fill(formatColor(r.format)).frame(width: 3.5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                                Text(r.calories > 0 ? "\(dateShort(r.date)) · \(r.minutes) мин · \(r.calories) ккал" : "\(dateShort(r.date)) · \(r.minutes) мин")
                                    .font(.system(size: 9)).foregroundStyle(T.dim)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.carousel)
        .navigationTitle("История")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: HistoryRow.self) { r in HistoryDetailView(row: r) }
        .task {
            if let list = try? await Api.history() { rows = list }
            loading = false
        }
        // Пропуск доехал позже — подтягиваем историю сразу, без выхода с экрана
        .onChange(of: WatchSession.shared.token) { _, t in
            guard t != nil else { return }
            Task { if let list = try? await Api.history() { rows = list } }
        }
    }
}

struct HistoryDetailView: View {
    let row: HistoryRow
    @State private var detail: HistoryDetail?

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    Metric(value: "\(row.minutes)", label: "мин", size: 19)
                    Metric(value: row.calories > 0 ? "\(row.calories)" : "—", label: "ккал", size: 19)
                    Metric(value: "\(detail?.xp ?? 0)", label: "XP", color: T.accent, size: 19)
                }
                .card()

                if let d = detail, !d.items.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(d.items.enumerated()), id: \.offset) { i, it in
                            HStack(spacing: 6) {
                                Text(it.name)
                                    .font(.system(size: 12)).lineLimit(1)
                                    .foregroundStyle(it.skipped ? T.faint : .white)
                                Spacer(minLength: 4)
                                Text(it.skipped ? "пропущено"
                                     : it.reps > 0 ? "\(it.reps)"
                                     : "\(it.seconds) с")
                                    .font(.system(size: 12, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(it.skipped ? T.faint : T.accent)
                            }
                            .padding(.vertical, 6)
                            if i < d.items.count - 1 { Divider().overlay(T.card) }
                        }
                    }
                    .card()
                } else {
                    ProgressView().padding(.top, 10)
                }
            }
            .padding(.horizontal, 3)
        }
        .navigationTitle(row.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { detail = try? await Api.historyItem(row.id) }
    }
}

func dateShort(_ iso: String) -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let d = f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) ?? Date()
    let out = DateFormatter()
    out.locale = Locale(identifier: "ru_RU")
    out.dateFormat = Calendar.current.isDateInToday(d) ? "'сегодня' HH:mm" : "d MMM"
    return out.string(from: d)
}
