import SwiftUI

/// Карта мышц: тело спереди и сзади, подсвечены задействованные группы (перенос `MuscleMap` старого приложения).
/// Группы те же, что у упражнений: CHEST, BACK, SHOULDERS, ARMS, CORE, LEGS, FULL_BODY, CARDIO_GROUP.
struct MuscleMap: View {
    let groups: [String]
    var height: CGFloat = 160
    var color: Color = T.accent

    private static let full: Set<String> = ["CHEST", "UPPER_BACK", "LOWER_BACK", "TRAPEZIUS", "FRONT_DELTOIDS", "BACK_DELTOIDS", "BICEPS", "TRICEPS",
                                             "FOREARM", "ABS", "OBLIQUES", "QUADRICEPS", "HAMSTRING", "CALVES", "GLUTEAL"]
    static func muscles(_ group: String) -> Set<String> {
        switch group {
        case "CHEST": return ["CHEST"]
        case "BACK": return ["UPPER_BACK", "LOWER_BACK", "TRAPEZIUS"]
        case "SHOULDERS": return ["FRONT_DELTOIDS", "BACK_DELTOIDS"]
        case "ARMS": return ["BICEPS", "TRICEPS", "FOREARM"]
        case "CORE": return ["ABS", "OBLIQUES"]
        case "LEGS": return ["QUADRICEPS", "HAMSTRING", "CALVES", "GLUTEAL", "ABDUCTOR", "ABDUCTORS"]
        case "FULL_BODY", "CARDIO_GROUP": return full
        default: return []
        }
    }

    private var active: Set<String> { groups.reduce(into: Set<String>()) { $0.formUnion(Self.muscles($1)) } }

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            figure(MuscleMapData.front)
            Spacer(minLength: 0)
            figure(MuscleMapData.back)
            Spacer(minLength: 0)
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("muscle-map")
        .accessibilityLabel(groups.map { ExLabels.muscle($0) }.joined(separator: ", "))
    }

    private func figure(_ parts: [MuscleMapData.Part]) -> some View {
        Canvas { ctx, size in
            let s = min(size.width / 100, size.height / 200)
            let dx = (size.width - 100 * s) / 2
            for part in parts {
                let on = active.contains(part.muscle)
                for poly in part.polygons where poly.count > 2 {
                    var p = Path()
                    p.move(to: CGPoint(x: dx + poly[0].x * s, y: poly[0].y * s))
                    for q in poly.dropFirst() { p.addLine(to: CGPoint(x: dx + q.x * s, y: q.y * s)) }
                    p.closeSubpath()
                    ctx.fill(p, with: .color(on ? color : T.border))
                }
            }
        }
        .aspectRatio(0.5, contentMode: .fit)
    }
}
