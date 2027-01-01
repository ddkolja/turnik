import SwiftUI

/// Одна карточка упражнения для правки: и в списке тренировки до старта, и в «Изменить тренировку» на паузе
/// (владелец, 18.12: везде одно и то же). Сверху — что это за упражнение (картинки, мышцы, описание), ниже — подходы,
/// повторы или секунды, отдых, «Заменить» и «Убрать».
struct ExerciseEditSheet: View {
    let exerciseId: String
    let name: String
    let isTime: Bool
    var perSide = false
    @Binding var sets: Int
    @Binding var value: Int          // повторы или секунды
    @Binding var rest: Int
    /// «Сумма»: общее число вместо подходов и повторов.
    var volume: Binding<Int>?
    var showsRest = true
    /// «На максимум»: числа нет.
    var toMax = false
    /// До старта число сохраняется с каждой цифрой; по ходу занятия — когда дописано.
    var live = false
    /// В круге упражнение делается один раз: подходов там нет.
    var showsSets = true
    var onReplace: (() -> Void)?
    var onRemove: (() -> Void)?
    var onDone: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var info: ExerciseItem?

    /// Следующее окно открывается, когда это уже закрылось: два окна подряд с одного экрана иначе не показываются.
    private func after(_ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { f() } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let volume {
                        SecondsField(title: tr("Всего повторов"), value: volume, range: 1...10000, step: 10, unit: "", live: live, id: "ee-volume")
                        HStack(spacing: 8) {
                            ForEach([50, 100, 200, 300], id: \.self) { v in
                                Button("\(v)") { hideKeyboard(); volume.wrappedValue = v }
                                    .buttonStyle(.bordered).tint(volume.wrappedValue == v ? T.accentText : T.textSecondary).font(.footnote.weight(.semibold)).accessibilityIdentifier("ee-volume-\(v)")
                            }
                        }
                    } else {
                        if showsSets || sets > 1 { Stepper(value: $sets, in: 1...100) { LabeledContent(tr("Подходы"), value: "\(sets)") }.accessibilityIdentifier("ee-sets") }
                        if toMax { LabeledContent(isTime ? tr("Время") : tr("Повторы"), value: tr("макс")).accessibilityIdentifier("ee-max") }
                        else if isTime { SecondsField(title: tr("Время"), value: $value, range: 5...3600, live: live, id: "ee-value") }
                        else { SecondsField(title: perSide ? tr("Повторы на сторону") : tr("Повторы"), value: $value, range: 1...10000, step: 1, unit: "", live: live, id: "ee-value") }
                    }
                    if showsRest {
                    SecondsField(title: tr("Отдых"), value: $rest, live: live, id: "ee-rest")
                    HStack(spacing: 8) {
                        ForEach([0, 15, 30, 60], id: \.self) { v in
                            Button(v == 0 ? tr("Без отдыха") : "\(v) " + tr("с")) { rest = v }
                                .buttonStyle(.bordered).tint(rest == v ? T.accentText : T.textSecondary).font(.footnote.weight(.semibold))
                        }
                    }
                    }
                }
                if onReplace != nil || onRemove != nil {
                    Section {
                        if let onReplace { Button(tr("Заменить это упражнение")) { dismiss(); after(onReplace) }.accessibilityIdentifier("ee-replace") }
                        if let onRemove { Button(tr("Убрать из тренировки"), role: .destructive) { dismiss(); after(onRemove) }.accessibilityIdentifier("ee-remove") }
                    }
                }
                if let info {
                    Section(tr("Что это за упражнение")) { ExerciseBody(ex: info).listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)) }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { onDone?(); dismiss() }.accessibilityIdentifier("ee-done") } }
            .task { info = await API.shared.exerciseCatalogCached().first { $0.id == exerciseId } }
        }
        .accessibilityIdentifier("exercise-edit")
    }
}
