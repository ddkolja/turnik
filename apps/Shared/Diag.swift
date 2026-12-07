import Foundation

/// Журнал запуска часов и связи: `Documents/diag.log`. Снимается с устройства по кабелю или Wi‑Fi, на экране не виден.
enum Diag {
    private static let queue = DispatchQueue(label: "turnik.diag")
    static func log(_ text: String) {
        let line = "\(ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime, .withFractionalSeconds])) \(text)\n"
        queue.async {
            let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("diag.log")
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 200_000 { try? FileManager.default.removeItem(at: url) }
            if let h = try? FileHandle(forWritingTo: url) { _ = try? h.seekToEnd(); try? h.write(contentsOf: Data(line.utf8)); try? h.close() }
            else { try? Data(line.utf8).write(to: url) }
        }
    }
}
