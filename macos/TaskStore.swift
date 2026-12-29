import Foundation
import SQLite3

enum StoreIssue: Error { case database, stale, invalid, missing }

/// Stores the existing ordered v3 document as one transaction. No task content in errors.
final class TaskStore {
    let root: URL
    var dbURL: URL { root.appendingPathComponent("tasks.sqlite3") }
    var backups: URL { root.appendingPathComponent("Backups", isDirectory:true) }
    private let fm = FileManager.default
    private(set) var backupFailed = false
    init(root: URL) { self.root = root.resolvingSymlinksInPath() }

    static func check(_ text:String) throws {
        guard let rows = try JSONSerialization.jsonObject(with:Data(text.utf8)) as? [[String:Any]],
              rows.allSatisfy({ $0["plan"] is String && $0["text"] is String && $0["versions"] is [Any] })
        else { throw StoreIssue.invalid }
    }
    func directory(_ url:URL) throws {
        try fm.createDirectory(at:url, withIntermediateDirectories:true, attributes:[.posixPermissions:0o700])
    }
    private func database<T>(create:Bool, _ body:(OpaquePointer) throws -> T) throws -> T {
        var handle:OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW | (create ? SQLITE_OPEN_CREATE : 0)
        guard let path = realpath(root.path,nil) else { throw StoreIssue.database }
        defer { free(path) }
        let code = sqlite3_open_v2(String(cString:path) + "/tasks.sqlite3",&handle,flags,nil)
        defer { sqlite3_close(handle) }
        guard code == SQLITE_OK, let db = handle else { throw StoreIssue.database }
        sqlite3_busy_timeout(db,1000)
        return try body(db)
    }
    private func run(_ db:OpaquePointer,_ sql:String) throws {
        guard sqlite3_exec(db,sql,nil,nil,nil)==SQLITE_OK else { throw StoreIssue.database }
    }
    private func fetch(_ db:OpaquePointer) throws -> String {
        var st:OpaquePointer?
        defer { sqlite3_finalize(st) }
        guard sqlite3_prepare_v2(db,"SELECT body FROM tasks WHERE id=1",-1,&st,nil)==SQLITE_OK,
              sqlite3_step(st)==SQLITE_ROW,let ptr = sqlite3_column_text(st,0),
              let text = String(bytes:UnsafeBufferPointer(start:ptr,count:Int(sqlite3_column_bytes(st,0))),encoding:.utf8)
        else { throw StoreIssue.database }
        try Self.check(text)
        return text
    }
    func read() throws -> String? {
        if !fm.fileExists(atPath:dbURL.path) {
            guard !fm.fileExists(atPath:backups.path) else { throw StoreIssue.missing }
            return nil
        }
        return try database(create:false) { try fetch($0) }
    }
    func save(_ text:String, expected:String?, restoring:Bool = false) throws {
        try Self.check(text)
        try directory(root)
        let first = expected == nil
        if first && !restoring && fm.fileExists(atPath:backups.path) { throw StoreIssue.missing }
        try database(create:first) { db in
            try run(db,"PRAGMA synchronous=FULL; BEGIN IMMEDIATE")
            do {
                if first {
                    try run(db,"CREATE TABLE tasks(id INTEGER PRIMARY KEY CHECK(id=1),body TEXT NOT NULL)")
                } else {
                    let old = try fetch(db)
                    guard old.utf8.elementsEqual(expected!.utf8) else { throw StoreIssue.stale }
                    if restoring {
                        try directory(backups)
                        try Data(old.utf8).write(to:backups.appendingPathComponent("before-restore-\(UUID().uuidString).json"),options:.atomic)
                    }
                }
                var st:OpaquePointer?
                defer { sqlite3_finalize(st) }
                guard sqlite3_prepare_v2(db,"INSERT OR REPLACE INTO tasks VALUES(1,?)",-1,&st,nil)==SQLITE_OK,
                      sqlite3_bind_text(st,1,text,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self))==SQLITE_OK,
                      sqlite3_step(st)==SQLITE_DONE,
                      try fetch(db).utf8.elementsEqual(text.utf8)
                else { throw StoreIssue.database }
                try run(db,"COMMIT")
            } catch {
                try? run(db,"ROLLBACK")
                throw error
            }
        }
        backup(text)
    }

    static func day(_ date:Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier:"en_US_POSIX")
        fmt.calendar = Calendar(identifier:.gregorian)
        fmt.timeZone = .current
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from:date)
    }
    /// Only automatic, dated files are rotated. Manual and pre-restore copies are independent.
    func backup(_ text:String, now:Date = Date()) {
        do {
            try Self.check(text)
            try directory(backups)
            let day = Self.day(now)
            let dest = backups.appendingPathComponent("daily-\(day).json")
            let data = Data(text.utf8)
            if (try? Data(contentsOf:dest)) != data { try data.write(to:dest,options:.atomic) }
            let cutoff = Self.day(Calendar(identifier:.gregorian).date(byAdding:.day,value:-29,to:now)!)
            for name in try fm.contentsOfDirectory(atPath:backups.path) {
                guard name.range(of:#"^daily-[0-9]{4}-[0-9]{2}-[0-9]{2}\.json$"#,options:.regularExpression) != nil,
                      String(name.dropFirst(6).prefix(10)) < cutoff else { continue }
                let item = backups.appendingPathComponent(name)
                guard try item.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else { continue }
                try fm.removeItem(at:item)
            }
            backupFailed = false
        } catch { backupFailed = true }
    }
}

extension TaskStore {
    // Only invoked after explicit confirmation when the live store is unavailable.
    func recover(_ raw:String) throws {
        try Self.check(raw)
        if let _ = try? read() { throw StoreIssue.stale }
        let rescue = root.appendingPathComponent("Recovery-\(UUID().uuidString)")
        try directory(rescue)
        let staged = TaskStore(root:rescue.appendingPathComponent("new"))
        try staged.save(raw,expected:nil)
        var moved:[(URL,URL)] = []
        do {
            for suffix in ["-journal","-shm","-wal",""] {
                let from = URL(fileURLWithPath:dbURL.path+suffix)
                if !fm.fileExists(atPath:from.path) { continue }
                let to = rescue.appendingPathComponent(from.lastPathComponent)
                try fm.moveItem(at:from,to:to)
                moved.append((from,to))
            }
            try fm.moveItem(at:staged.dbURL,to:dbURL)
        } catch {
            for (from,to) in moved.reversed() { try? fm.moveItem(at:to,to:from) }
            throw error
        }
        backup(raw)
    }
}
