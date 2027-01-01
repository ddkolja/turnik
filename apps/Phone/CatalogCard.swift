import SwiftUI

/// Формат тренировки: подпись, цвет и значок. Цвет всегда сопровождается словом.
struct FormatStyle {
    let label: String
    let color: Color
    let symbol: String
}

func formatStyle(_ type: String) -> FormatStyle {
    switch type {
    case "CIRCUIT", "FOR_TIME": return FormatStyle(label: tr("Круговая"), color: Color(red: 0.30, green: 0.67, blue: 0.97), symbol: "arrow.triangle.2.circlepath")
    case "VOLUME": return FormatStyle(label: tr("Сумма"), color: Color(red: 1.0, green: 0.42, blue: 0.21), symbol: "sum")
    case "LADDER": return FormatStyle(label: tr("Лесенка"), color: Color(red: 0.31, green: 0.80, blue: 0.77), symbol: "stairs")
    case "MAX_REPS": return FormatStyle(label: tr("На максимум"), color: Color(red: 1.0, green: 0.30, blue: 0.43), symbol: "flame.fill")
    case "AMRAP": return FormatStyle(label: "AMRAP", color: Color(red: 0.65, green: 0.37, blue: 0.92), symbol: "infinity")
    case "EMOM": return FormatStyle(label: "EMOM", color: Color(red: 0.18, green: 0.83, blue: 0.45), symbol: "timer")
    case "TABATA": return FormatStyle(label: tr("Табата"), color: Color(red: 1.0, green: 0.72, blue: 0.0), symbol: "bolt.fill")
    default: return FormatStyle(label: tr("Подходы"), color: Color(red: 0.53, green: 0.56, blue: 0.59), symbol: "list.number")
    }
}

/// Строка каталога: плитка (обложка или значок формата), название, одна строка фактов, сложность, избранное.
/// Плотная, чтобы просматривать сотни тренировок, а не листать по одной.
struct CatalogRow: View {
    let w: WorkoutRow
    let fav: Bool
    let onFav: () -> Void

    var body: some View {
        let f = formatStyle(w.workoutType)
        HStack(spacing: 14) {
            thumb(f)
            VStack(alignment: .leading, spacing: 3) {
                Text(w.nameRu).font(.system(size: 17, weight: .bold)).foregroundStyle(T.text).lineLimit(2)
                (Text(f.label).foregroundStyle(f.color).fontWeight(.semibold) + Text(" · \(facts)").foregroundStyle(T.textSecondary))
                    .font(.system(size: 13)).lineLimit(1)
                HStack(spacing: 8) {
                    HStack(spacing: 3) {
                        ForEach(1...5, id: \.self) { d in Circle().fill(d <= w.difficulty ? T.accent : T.border).frame(width: 6, height: 6) }
                    }.accessibilityHidden(true)
                    if w.own { Text(tr("моя")).font(.caption2.weight(.heavy)).foregroundStyle(T.accentText) }
                }
            }
            Spacer(minLength: 0)
            Button(action: onFav) {
                Image(systemName: fav ? "heart.fill" : "heart").font(.system(size: 19))
                    .foregroundStyle(fav ? T.heart : T.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(fav ? tr("Убрать из избранного") : tr("В избранное")).accessibilityIdentifier("wfav-\(w.slug)")
        }
        .padding(.vertical, 12).frame(minHeight: 64)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var facts: String {
        var p = ["\(w.durationMinutes) \(tr("мин"))"]
        if w.mainCount > 0 { p.append("\(w.mainCount) \(tr("упр."))") }
        if w.cycles > 1, w.workoutType != "SETS_REPS", w.workoutType != "LADDER", w.workoutType != "VOLUME" { p.append("\(w.cycles) \(plural(w.cycles, tr("круг"), tr("круга"), tr("кругов")))") }
        return p.joined(separator: " · ")
    }

    @ViewBuilder private func thumb(_ f: FormatStyle) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(T.surface2)
            Image(systemName: f.symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(f.color)
            if !w.imageUrl.isEmpty, let u = API.shared.mediaURL(w.imageUrl) {
                AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }.frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 14)).accessibilityHidden(true)
    }
}
