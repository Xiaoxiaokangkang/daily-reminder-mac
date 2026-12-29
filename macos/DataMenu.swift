import AppKit
import WebKit
import UniformTypeIdentifiers

extension Reminder: WKUIDelegate {
    static func storage() -> TaskStore {
        #if SMOKE
        let root = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("isolated")
        #else
        let root = URL.applicationSupportDirectory.appendingPathComponent("org.dailyreminder.community",isDirectory:true)
        #endif
        return TaskStore(root:root)
    }

    func configureData(_ bar:NSMenu) {
        let menu = NSMenu(title:"数据")
        bar.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = menu
        for (label,action) in [("导出全部任务…",#selector(exportTasks)),("从备份恢复…",#selector(importTasks)),
                               ("打开备份文件夹",#selector(openBackups)),("查看保存状态",#selector(saveStatus))] {
            menu.addItem(withTitle:label,action:action,keyEquivalent:"").target = self
        }
        web.uiDelegate = self
        var boot = "Object.defineProperty(window,'paperMac',{value:true});"
        #if SMOKE
        if CommandLine.arguments.last == "write" {
            boot += """
            localStorage.setItem('tasks_v3',JSON.stringify([{text:'升级样本',plan:'2020-01-01',completedDay:'2020-01-02',ended:null,versions:[{day:'2020-01-02',text:'历史修改'}],orders:{'2020-01-02':0}}]));
            localStorage.setItem('tasks_v2',JSON.stringify([{text:'旧条目',createdAt:'2020-01-01',done:true}]));
            """
        }
        #endif
        web.configuration.userContentController.addUserScript(WKUserScript(source:boot,injectionTime:.atDocumentStart,forMainFrameOnly:true))
        NotificationCenter.default.addObserver(self,selector:#selector(daily),name:.NSCalendarDayChanged,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(daily),name:NSWorkspace.didWakeNotification,object:nil)
    }

    func webView(_ webView:WKWebView,runJavaScriptTextInputPanelWithPrompt prompt:String,
                 defaultText:String?,initiatedByFrame frame:WKFrameInfo,
                 completionHandler:@escaping @MainActor (String?)->Void) {
        guard prompt == "paper.tasks.v1",frame.isMainFrame,
              let source = frame.request.url, source.isFileURL,
              source.standardizedFileURL.path == Bundle.main.url(forResource:"desktop-sidebar",withExtension:"html")?.standardizedFileURL.path,
              let input = defaultText?.data(using:.utf8),
              let msg = try? JSONDecoder().decode([String:String].self,from:input)
        else { completionHandler(nil); return }
        do {
            switch msg["op"] {
            case "read":
                completionHandler(try store.read() ?? "new")
                return
            case "seed":
                guard let raw = msg["raw"] else { throw StoreIssue.invalid }
                try store.save(raw,expected:nil)
            case "save":
                guard let old = msg["expected"],let raw = msg["raw"] else { throw StoreIssue.invalid }
                try store.save(raw,expected:old)
            default: throw StoreIssue.invalid
            }
            completionHandler("ok")
            checkBackup()
        } catch { completionHandler(nil) }
    }

    func notice(_ title:String,_ detail:String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
    func checkBackup() {
        if !store.backupFailed { notified = false; return }
        guard !notified else { return }
        notified = true
        DispatchQueue.main.async {
            self.notice("任务已保存，但自动备份未完成","请检查磁盘空间及文件权限，或从「数据」导出副本。")
        }
    }
    @objc func daily() {
        // Do not replace a good backup if the page cannot validate the database.
        web.evaluateJavaScript("snapshot !== null && snapshot !== undefined ? snapshot.stamp : null") { value,_ in
            guard let text = value as? String,let current = try? self.store.read(),
                  current.utf8.elementsEqual(text.utf8) else { return }
            self.store.backup(current)
            self.checkBackup()
        }
    }
    @objc func saveStatus() {
        guard let raw = try? store.read() else {
            notice("无法读取任务库","请保留原文件，检查「数据 → 从备份恢复」。"); return
        }
        let date = TaskStore.day(Date())
        let saved = try? Data(contentsOf:store.backups.appendingPathComponent("daily-\(date).json"))
        let ok = saved == Data(raw.utf8) && !store.backupFailed
        notice("任务库可读取", ok ? "今天的备份与任务库一致。只包含已提交的任务和历史。":"未确认今天的备份。请检查磁盘空间或导出副本。")
    }
    @objc func openBackups() {
        if !NSWorkspace.shared.open(store.backups) { notice("备份目录暂不可用","请检查本地存储。") }
    }
    @objc func exportTasks() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "每日提醒-\(TaskStore.day(Date())).json"
        guard panel.runModal() == .OK,let url = panel.url else { return }
        do {
            guard !url.resolvingSymlinksInPath().path.hasPrefix(store.root.resolvingSymlinksInPath().path+"/"),
                  let text = try store.read() else { throw StoreIssue.invalid }
            try Data(text.utf8).write(to:url,options:.atomic)
            notice("任务已导出","文件含全部任务和历史，请妥善保管。")
        } catch { notice("未能导出","请确认任务库可读，并在应用数据目录外选择可写位置。") }
    }
    @objc func importTasks() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = store.backups
        guard panel.runModal() == .OK,let url = panel.url else { return }
        do {
            let raw = try String(contentsOf:url,encoding:.utf8)
            try TaskStore.check(raw)
            validateImport(raw) { count in
                guard let count else { self.invalidImport(); return }
                self.confirmImport(raw,count)
            }
        } catch { invalidImport() }
    }
    func validateImport(_ raw:String, completion:@escaping @MainActor (Int?)->Void) {
        web.callAsyncJavaScript("return checkedRows(raw).length",arguments:["raw":raw],in:nil,in:.page) { result in
            completion((try? result.get()) as? Int)
        }
    }
    func invalidImport() { notice("备份文件无效","请选择每日提醒导出的任务 JSON 文件。原数据未改动。") }
    func confirmImport(_ raw:String,_ count:Int) {
        let prior = try? store.read()
        let alert = NSAlert()
        alert.messageText = "用备份中的 \(count) 条记录替换全部任务？"
        alert.informativeText = prior == nil
          ? "当前库不可读。已有数据库文件将单独保留。此操作不会合并任务。"
          : "包含历史记录，不会合并。替换前会在备份目录保存当前任务副本。未提交的编辑不会包含在内。"
        alert.addButton(withTitle:"取消")
        alert.addButton(withTitle:"替换并恢复")
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            if prior == nil { try store.recover(raw) }
            else { try store.save(raw,expected:prior,restoring:true) }
            checkBackup()
            web.evaluateJavaScript("renderTasks(); snapshot !== null") { success,_ in
                if success as? Bool == true { self.notice("任务已恢复","请查看日历和任务列表。") }
                else { self.notice("任务已写入，但页面未刷新","请退出并重新打开应用。") }
            }
        } catch { notice("未完成恢复","请核对磁盘空间和任务库状态后重试，保留备份文件。") }
    }
}
