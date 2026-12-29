import Foundation

@main
enum StorageTest {
    static func expectError(_ body:() throws -> Void) {
        do { try body(); fatalError("expected failure") } catch {}
    }
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("paper-test-"+UUID().uuidString)
        let store = TaskStore(root:root)
        let a = #"[{"text":"样本 🌿","plan":"2026-01-01","completedDay":null,"ended":null,"versions":[],"orders":{"2026-01-01":0}}]"#
        let b = a.replacingOccurrences(of:"样本",with:"第二条")
        let absent = try store.read()
        precondition(absent == nil)
        try store.save(a,expected:nil)
        expectError { try store.save("{}",expected:a) }
        expectError { try store.save(b,expected:"[]") }
        expectError { try store.save(b,expected:nil) }
        let prior = try store.read()
        precondition(prior == a)
        try store.save(b,expected:a)
        try store.save(a,expected:b,restoring:true)
        let copy = try fm.contentsOfDirectory(atPath:store.backups.path).first{$0.hasPrefix("before-restore-")}!
        let contents = try String(contentsOf:store.backups.appendingPathComponent(copy),encoding:.utf8)
        precondition(contents == b)
        let cal = Calendar(identifier:.gregorian)
        let now = Date()
        for i in -40...0 {
            store.backup(a,now:cal.date(byAdding:.day,value:i,to:now)!)
        }
        let files = try fm.contentsOfDirectory(atPath:store.backups.path)
        precondition(files.contains(copy) && files.filter{$0.hasPrefix("daily-")}.count == 30)
        let moved = root.appendingPathComponent("removed-for-test.sqlite3")
        try fm.moveItem(at:store.dbURL,to:moved)
        expectError { _ = try store.read() }
        expectError { try store.save("[]",expected:nil) }
        try Data("damaged".utf8).write(to:store.dbURL)
        expectError { _ = try store.read() }
        try store.recover(contents)
        let recovered = try TaskStore(root:root).read()
        precondition(recovered == b)
        let rescue = try fm.contentsOfDirectory(atPath:root.path).first{$0.hasPrefix("Recovery-")}!
        let old = try Data(contentsOf:root.appendingPathComponent(rescue).appendingPathComponent("tasks.sqlite3"))
        precondition(old == Data("damaged".utf8))
        let failed = TaskStore(root:root.appendingPathComponent("backup-failure"))
        try failed.save(a,expected:nil)
        try fm.moveItem(at:failed.backups,to:root.appendingPathComponent("blocked"))
        try Data().write(to:failed.backups)
        try failed.save(b,expected:a)
        let saved = try failed.read()
        precondition(failed.backupFailed && saved == b)
        expectError { try failed.save(a,expected:b,restoring:true) }
        let kept = try failed.read()
        precondition(kept == b)
        print("PASS SQLite, stale writes, 30 dates, restore, damaged/missing store, blocked backups")
    }
}
