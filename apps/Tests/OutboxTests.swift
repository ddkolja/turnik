import XCTest
@testable import Turnik

/// Очередь отправки: ошибка чтения не должна считаться отправкой (STABILIZATION 2.1).
final class OutboxTests: XCTestCase {
    private var root: URL!
    private var savedBase: URL!

    override func setUpWithError() throws {
        savedBase = Outbox.base
        root = FileManager.default.temporaryDirectory.appendingPathComponent("outbox-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        Outbox.base = root
        Outbox.accountOverride = "tester"
    }

    override func tearDownWithError() throws {
        Outbox.base = savedBase
        Outbox.accountOverride = nil
        try? FileManager.default.removeItem(at: root)
    }

    func testUnreadableRecordIsNotReportedAsSent() async throws {
        let id = UUID()
        XCTAssertTrue(Outbox.put(id, Data("{}".utf8)))
        let path = root.appendingPathComponent("outbox/tester/\(id.uuidString).json").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path) }
        guard (try? Data(contentsOf: URL(fileURLWithPath: path))) == nil else {
            throw XCTSkip("чтение без прав не запрещено в этой среде")
        }
        switch await Outbox.send(id) {
        case .sent: XCTFail("ошибка чтения записана как отправленная")
        case .retryLater, .rejected: break
        }
        XCTAssertTrue(Outbox.isPending(id), "запись должна остаться в очереди")
    }

    func testMissingRecordIsNothingToSend() async {
        switch await Outbox.send(UUID()) {
        case .sent: break
        default: XCTFail("пустая очередь не должна давать ошибку")
        }
    }

    func testPutReportsFailureWhenDirectoryIsNotWritable() throws {
        let blocked = root.appendingPathComponent("outbox/tester", isDirectory: true)
        _ = Outbox.put(UUID(), Data("x".utf8))   // создаёт каталог учётки
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: blocked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: blocked.path) }
        XCTAssertFalse(Outbox.put(UUID(), Data("y".utf8)), "сбой записи не должен выглядеть как сохранённое")
    }
}

extension OutboxTests {
    func testRecordsOfOneAccountAreNotVisibleToAnother() {
        Outbox.accountOverride = "alice"
        let id = UUID()
        XCTAssertTrue(Outbox.put(id, Data("a".utf8)))
        Outbox.accountOverride = "bob"
        XCTAssertFalse(Outbox.pending.contains(id), "чужая запись не должна быть в очереди")
        XCTAssertFalse(Outbox.isPending(id))
        Outbox.accountOverride = "alice"
        XCTAssertTrue(Outbox.pending.contains(id))
        Outbox.accountOverride = nil
    }

    func testSignedOutUsesIsolatedQueue() {
        Outbox.accountOverride = ""
        let id = UUID()
        XCTAssertTrue(Outbox.put(id, Data("n".utf8)))
        Outbox.accountOverride = "carol"
        XCTAssertFalse(Outbox.pending.contains(id))
        Outbox.accountOverride = nil
    }

    func testLegacyRecordsMoveAsideAndAreNotPending() throws {
        let flat = root.appendingPathComponent("outbox", isDirectory: true)
        try FileManager.default.createDirectory(at: flat, withIntermediateDirectories: true)
        let old = UUID()
        try Data("{}".utf8).write(to: flat.appendingPathComponent("\(old.uuidString).json"))
        Outbox.accountOverride = "dave"
        XCTAssertFalse(Outbox.pending.contains(old))
        XCTAssertTrue(FileManager.default.fileExists(atPath: flat.appendingPathComponent("legacy/\(old.uuidString).json").path))
        Outbox.accountOverride = nil
    }

    func testNewerRevisionSurvivesLateConfirmation() throws {
        let id = UUID()
        let sent = Data(#"{"revision":0}"#.utf8)
        let newer = Data(#"{"revision":1}"#.utf8)
        XCTAssertTrue(Outbox.put(id, sent))
        XCTAssertTrue(Outbox.put(id, newer, replace: true))   // пока ждали ответ, записали новую ревизию
        Outbox.removeIfUnchanged(id, sent: sent)
        XCTAssertEqual(Outbox.body(id), newer, "ответ на старую ревизию не должен удалять новую")
        Outbox.removeIfUnchanged(id, sent: newer)
        XCTAssertFalse(Outbox.isPending(id))
    }
}
