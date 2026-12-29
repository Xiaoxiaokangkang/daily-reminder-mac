import AppKit
import WebKit

final class PaperWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "q": NSApp.terminate(nil); return true
            case "w": performClose(nil); return true
            case "a", "c", "x", "v", "z":
                let actions = ["a":"selectAll:", "c":"copy:", "x":"cut:", "v":"paste:", "z":"undo:"]
                if let key = event.charactersIgnoringModifiers, let action = actions[key],
                   NSApp.sendAction(NSSelectorFromString(action), to:nil, from:self) { return true }
            default: break
            }
        }
        return super.performKeyEquivalent(with:event)
    }
}

@MainActor
final class Reminder: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate {
    let window = PaperWindow(contentRect: NSRect(x:0,y:0,width:320,height:664),
                             styleMask:[.titled,.closable,.miniaturizable,.resizable], backing:.buffered, defer:false)
    let web = WKWebView()
    let store = Reminder.storage()
    var notified = false
    let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    let prefs = UserDefaults.standard
    var positioning = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.title = "每日提醒"
        window.contentMinSize = NSSize(width:280,height:360)
        let bar = NSMenu()
        let main = NSMenu()
        bar.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = main
        main.addItem(withTitle:"退出每日提醒",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let actions = NSMenu(title:"窗口")
        bar.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = actions
        actions.addItem(withTitle:"显示每日提醒",action:#selector(restore),keyEquivalent:"1").target = self
        actions.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        actions.addItem(withTitle:"缩放",action:#selector(NSWindow.performZoom(_:)),keyEquivalent:"")
        actions.addItem(withTitle:"恢复默认大小",action:#selector(resetSize),keyEquivalent:"0").target = self
        configureData(bar)
        NSApp.mainMenu = bar
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(srgbRed:250/255,green:248/255,blue:243/255,alpha:1)
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named:.aqua)
        window.contentView = web
        window.level = prefs.bool(forKey:"unpin") ? .normal : .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone]
        if let button = status.button {
            button.image = NSImage(systemSymbolName:"checklist",accessibilityDescription:"每日提醒")
            button.toolTip = "每日提醒 · 点击显示或最小化，右键设置或退出"
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on:[.leftMouseUp,.rightMouseUp])
        }
        if !window.setFrameUsingName("PaperPosition") { dockRight() }
        fit()
        window.delegate = self
        web.navigationDelegate = self
        guard let page = Bundle.main.url(forResource:"desktop-sidebar",withExtension:"html") else {
            failure(); return
        }
        web.loadFileURL(page,allowingReadAccessTo:page)
        show()
        #if SMOKE
        DispatchQueue.main.asyncAfter(deadline:.now()+15) { exit(10) }
        #endif
    }

    func failure() {
        #if SMOKE
        exit(11)
        #else
        let alert = NSAlert()
        alert.messageText = "无法打开每日提醒页面"
        alert.informativeText = "请退出后检查应用资源是否完整。"
        alert.runModal()
        NSApp.terminate(nil)
        #endif
    }

    @objc func restore() { show() }
    @objc func resetSize() {
        window.setContentSize(NSSize(width:320,height:664))
        show()
    }
    func show() {
        if window.isMiniaturized { window.deminiaturize(nil) }
        fit()
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
        show()
        return true
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        window.miniaturize(nil)
        return false
    }
    @objc func toggle() {
        if window.isVisible && !window.isMiniaturized { window.miniaturize(nil) } else { show() }
    }
    @objc func clicked(_ sender:NSStatusBarButton) {
        if NSApp.currentEvent?.type != .rightMouseUp && NSApp.currentEvent?.modifierFlags.contains(.control) != true {
            toggle()
            return
        }
        let menu = NSMenu()
        func item(_ title:String, _ action:Selector) -> NSMenuItem {
            let entry = menu.addItem(withTitle:title,action:action,keyEquivalent:"")
            entry.target = self
            return entry
        }
        _ = item(window.isVisible && !window.isMiniaturized ? "最小化每日提醒" : "显示每日提醒", #selector(toggle))
        item("始终置顶", #selector(pin)).state = window.level == .floating ? .on : .off
        _ = item("恢复默认大小", #selector(resetSize))
        _ = item("靠右停放", #selector(park))
        menu.addItem(.separator())
        _ = item("退出每日提醒", #selector(quit))
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:sender.bounds.maxY),in:sender)
    }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func pin() {
        window.level = window.level == .floating ? .normal : .floating
        prefs.set(window.level == .normal,forKey:"unpin")
    }
    @objc func park() { dockRight(); show() }
    var area:NSRect { (window.screen ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame }
    func dockRight() {
        let a = area
        window.setFrameTopLeftPoint(NSPoint(x:a.maxX-window.frame.width-12,y:a.maxY-12))
    }
    func fit() {
        guard !positioning, !window.isMiniaturized, !window.inLiveResize else { return }
        positioning = true
        defer { positioning = false }
        let a = area.insetBy(dx:12,dy:12)
        var f = window.frame
        f.size.height = min(a.height, f.height)
        f.size.width = min(a.width, f.width)
        f.origin.x = min(max(f.minX,a.minX),a.maxX-f.width)
        f.origin.y = min(max(f.minY,a.minY),a.maxY-f.height)
        if f.minX-a.minX < 16 { f.origin.x = a.minX }
        if a.maxX-f.maxX < 16 { f.origin.x = a.maxX-f.width }
        if window.frame != f { window.setFrame(f,display:true) }
        window.saveFrame(usingName:"PaperPosition")
    }
    func windowDidEndLiveResize(_ notification:Notification) { fit() }
    func windowDidResize(_ notification:Notification) { windowDidMove(notification) }
    func windowDidMove(_ notification:Notification) {
        if positioning { return }
        NSObject.cancelPreviousPerformRequests(withTarget:self,selector:#selector(settle),object:nil)
        perform(#selector(settle),with:nil,afterDelay:0.15)
    }
    @objc func settle() {
        if NSEvent.pressedMouseButtons & 1 == 0 { fit() }
        else { perform(#selector(settle),with:nil,afterDelay:0.15) }
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) { fit() }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error) { failure() }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {
        web.evaluateJavaScript("""
            const sheet = document.createElement('style');
            sheet.textContent = `
            body{padding:0;background:var(--paper)}
            .widget{width:100%;margin:0;border-radius:0;box-shadow:none;display:flex;flex-direction:column;height:100vh;overflow:auto}
            .calendar,.quote{flex:none}
            .tasks{display:flex;flex-direction:column;flex:1 0 auto;min-height:0}
            .tasks .task-list,.tasks:has(#entry[hidden]) .task-list{height:0;flex:1 0 82px}
            .task-empty{padding:20px 0}
            @media(min-width:700px){
              .widget{display:grid;grid-template-columns:minmax(280px,36%) 1fr;grid-template-rows:244px 1fr}
              .tasks{grid-area:1/2/3/3;border-left:1px solid var(--rule);min-height:320px}
              .quote{align-self:stretch}
            }`;
            document.head.appendChild(sheet); true;
            """) { _,error in
            if error != nil { self.failure(); return }
            self.daily()
            #if SMOKE
            self.smoke()
            #endif
        }
    }
    #if SMOKE
    func smoke() {
        let write = CommandLine.arguments.last == "write"
        dockRight()
        fit()
        guard abs(window.frame.maxX-area.maxX+12)<1, window.level == .floating else { exit(12) }
        pin()
        guard window.level == .normal else { exit(13) }
        pin()
        guard NSApp.activationPolicy() == .regular,
              window.standardWindowButton(.miniaturizeButton)?.isEnabled == true,
              window.standardWindowButton(.zoomButton)?.isEnabled == true,
              window.styleMask.contains(.resizable) else { exit(17) }
        if !write && abs(window.frame.width-410)>1 { exit(18) }
        window.setContentSize(NSSize(width:410,height:570))
        fit()
        guard abs(window.frame.width-410)<1 else { exit(19) }
        window.performClose(nil)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.7) {
            guard self.window.isMiniaturized else { exit(14) }
            _ = self.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.7) {
                guard self.window.isVisible && !self.window.isMiniaturized else { exit(15) }
                self.checkPage(write)
            }
        }
    }
    func checkPage(_ write:Bool) {
        let setup = write ? """
        if(readTasks().rows.length!==1) return false;
        document.getElementById('taskInput').value='隔离测试';
        document.getElementById('taskAdd').click();
        """ : ""
        web.evaluateJavaScript("""
        (()=>{if(!snapshot) readTasks();\(setup)
        return document.querySelector('.widget').offsetWidth===410 && document.getElementById('taskCount').textContent.trim().replaceAll(' ','')==='0/1'
            && document.getElementById('taskList').textContent.includes('隔离测试')
            && JSON.parse(localStorage.getItem('tasks_v3')).length===1
            && JSON.parse(localStorage.getItem('tasks_v2'))[0].text==='旧条目'
            && readTasks().rows.length===2 && readTasks().rows[0].versions[0].text==='历史修改'
            && readTasks().rows[0].orders['2020-01-02']===0;
        })()
        """) { result,error in
            guard result as? Bool == true else { print("task check failed",error as Any); exit(16) }
            guard let text = try? self.store.read(), !self.store.backupFailed else { exit(20) }
            self.validateImport(text) { n in
                guard n == 2 else { exit(21) }
                self.validateImport("[{}]") { invalid in
                    guard invalid == nil else { exit(22) }
                    print(write ? "PASS write + v3 + import validation" : "PASS relaunch")
                    DispatchQueue.main.asyncAfter(deadline:.now()+1) { self.quit() }
                }
            }
        }
    }
    #endif
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = Reminder()
app.delegate = delegate
app.run()
