import SwiftUI
import UIKit

// Общие детали нового вида телефона (макет владельца от 11.12.2026): одно место, чтобы экраны не повторяли вёрстку.

/// Заголовок раздела: короткая оранжевая планка (турник) над крупным названием.
struct PlankTitle: View {
    let text: String
    var size: CGFloat = 34
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(T.accent).frame(width: 34, height: 5).accessibilityHidden(true)
            Text(text).font(.display(size, .bold)).tracking(1).textCase(.uppercase).foregroundStyle(T.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Карточка: поверхность, рамка, скругление 16.
    func designCard(radius: CGFloat = 16, fill: Color = T.surface) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(T.border, lineWidth: 1))
    }
}

/// Шапка вкладки: планка, крупное название, подпись и при нужде кнопка справа.
struct TabHeader<Trailing: View>: View {
    let title: String
    var sub = ""
    var subID = ""
    var size: CGFloat = 34
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                PlankTitle(text: title, size: size)
                if !sub.isEmpty { Text(sub).font(.system(size: 13, weight: .semibold)).foregroundStyle(T.textSecondary).accessibilityIdentifier(subID) }
            }
            Spacer(minLength: 0)
            trailing()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension TabHeader where Trailing == EmptyView {
    init(title: String, size: CGFloat = 34) { self.init(title: title, size: size) { EmptyView() } }
}

/// Переключатель разделов: одна рамка, выбранный — акцентный.
struct SegBar<V: Hashable>: View {
    let options: [(V, String)]
    let selected: V
    let idPrefix: String
    let pick: (V) -> Void
    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { v, label in
                let on = v == selected
                Button { pick(v) } label: {
                    Text(label).font(.system(size: 13, weight: on ? .heavy : .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? T.accent : Color.clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .foregroundStyle(on ? T.onAccent : T.text).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("\(idPrefix)-\(v)").accessibilityAddTraits(on ? .isSelected : [])
            }
        }.padding(4).designCard(radius: 15)
    }
}

/// Подпись над блоком: мелкая, разрядкой.
struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 12, weight: .heavy)).tracking(1.4).foregroundStyle(T.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

/// Кнопка-«пилюля» (разделы, фильтры): высота 44, рамка 1,5; включённая — акцентная.
struct PillStyle: ButtonStyle {
    var on = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44)
            .background(on ? T.accent.opacity(0.18) : T.surface, in: Capsule())
            .overlay(Capsule().stroke(on ? T.accent : T.border, lineWidth: 1.5))
            .foregroundStyle(on ? T.accentText : T.text)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Секунды: можно вбить любое число (с клавиатуры) или шагать «−» и «+». Значение применяется, когда человек закончил ввод,
/// а не на каждой цифре — иначе «120» уходило бы тремя правками («1», «12», «120»).
/// Убрать клавиатуру, где бы ни стоял фокус: ввод секунд подтверждается уходом фокуса.
@MainActor func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Введённое не пропадает молча: смахнуть окно нельзя, «Отмена» спрашивает.
struct UnsavedGuard: ViewModifier {
    let changed: Bool
    @Binding var ask: Bool
    let close: () -> Void
    func body(content: Content) -> some View {
        content.interactiveDismissDisabled(changed)
            .confirmationDialog(tr("Закрыть без сохранения?"), isPresented: $ask, titleVisibility: .visible) {
                Button(tr("Не сохранять"), role: .destructive, action: close).accessibilityIdentifier("unsaved-discard")
                Button(tr("Продолжить правку"), role: .cancel) {}
            } message: { Text(tr("Всё, что вы поменяли, пропадёт.")) }
    }
}
extension View {
    func unsavedGuard(_ changed: Bool, ask: Binding<Bool>, close: @escaping () -> Void) -> some View { modifier(UnsavedGuard(changed: changed, ask: ask, close: close)) }
}

struct SecondsField: View {
    let title: String
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...3600
    var step = 5
    var unit = tr("с")
    /// Отдавать число с каждой цифрой, а не когда поле покинули: окно можно закрыть, не убирая клавиатуру.
    var live = false
    let id: String
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.subheadline).lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
            stepButton("minus", -step, label: tr("Меньше"))
            TextField("0", text: $text)
                .keyboardType(.numberPad).multilineTextAlignment(.center).font(.system(size: 17, weight: .semibold)).monospacedDigit()
                .frame(width: 64, height: 44).background(T.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .focused($focused)
                .onChange(of: text) { _, t in let d = String(t.filter(\.isNumber).prefix(String(range.upperBound).count)); if d != t { text = d }
                    if live, focused, let n = Int(d), range.contains(n), n != value { value = n } }
                .onChange(of: focused) { _, f in if !f { commit() } }
                .accessibilityIdentifier(id).accessibilityLabel(title)
                .toolbar { ToolbarItemGroup(placement: .keyboard) { if focused { Spacer(); Button(tr("Готово")) { focused = false; hideKeyboard() }.accessibilityIdentifier("seconds-done") } } }
            if !unit.isEmpty { Text(unit).foregroundStyle(T.textSecondary) }
            stepButton("plus", step, label: tr("Больше"))
        }
        .frame(minHeight: 44)
        .onAppear { text = String(value) }
        .onChange(of: value) { _, v in if Int(text) != v { text = String(v); focused = false } }
        .onDisappear { if focused { commit() } }
    }

    private func clamp(_ n: Int) -> Int { min(range.upperBound, max(range.lowerBound, n)) }

    private func commit() {
        let n = clamp(Int(text) ?? value)
        text = String(n)
        if n != value { value = n }
    }

    private func stepButton(_ symbol: String, _ d: Int, label: String) -> some View {
        Button {
            focused = false; hideKeyboard()
            let n = clamp(value + d); text = String(n); value = n
        } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44)
                .background(T.surface2, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).foregroundStyle(T.text)
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityIdentifier("\(id)-\(d < 0 ? "minus" : "plus")")
    }
}

/// Быстрые значения отдыха одним нажатием («у всех», «между кругами»); нужная цифра, которой тут нет, вбивается в поле выше.
struct RestPresets: View {
    let values: [Int]
    let current: Int?
    let idPrefix: String
    let apply: (Int) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { v in
                    Button { hideKeyboard(); apply(v) } label: { Text(v == 0 ? tr("Без отдыха") : "\(v) " + tr("с")) }
                        .buttonStyle(PillStyle(on: current == v)).frame(minWidth: 64).fixedSize(horizontal: true, vertical: false)
                        .accessibilityIdentifier("\(idPrefix)-\(v)").accessibilityAddTraits(current == v ? .isSelected : [])
                }
            }
        }
    }
}
