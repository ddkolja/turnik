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
                    Stepper(value: $sets, in: 1...30) { LabeledContent(tr("Подходы"), value: "\(sets)") }.accessibilityIdentifier("ee-sets")
                    if isTime {
                        Stepper(value: $value, in: 5...1800, step: 5) { LabeledContent(tr("Время"), value: "\(value) \(tr("с"))") }.accessibilityIdentifier("ee-value")
                    } else {
                        Stepper(value: $value, in: 1...999) { LabeledContent(perSide ? tr("Повторы на сторону") : tr("Повторы"), value: "\(value)") }.accessibilityIdentifier("ee-value")
                    }
                    SecondsField(title: tr("Отдых"), value: $rest, id: "ee-rest")
                    HStack(spacing: 8) {
                        ForEach([0, 15, 30, 60], id: \.self) { v in
                            Button(v == 0 ? tr("Без отдыха") : "\(v) " + tr("с")) { rest = v }
                                .buttonStyle(.bordered).tint(rest == v ? T.accent : T.textSecondary).font(.footnote.weight(.semibold))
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
