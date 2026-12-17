import AppKit
import SwiftUI
import MacSensesCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    @MainActor let engine = Engine()
    private var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var flashTask: DispatchWorkItem?

    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        StarPrompt.noteLaunch()
        Updates.shared.start()
        buildMainMenu()
        buildStatusItem()
        engine.onActivity = { [weak self] in self?.flashIcon() }
        engine.start()
        showWindow()
    }

    @MainActor
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Janela

    @MainActor
    func showWindow() {
        if window == nil {
            let host = NSHostingView(rootView: RootView(engine: engine))
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 744),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "MacSenses"
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.contentView = host
            w.center()
            window = w
            // Só redesenha (traço ao vivo, dedos no trackpad) quando a janela está mesmo na tela.
            let nc = NotificationCenter.default
            nc.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateVisibility() }
            }
            nc.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.engine.state.windowVisible = false
                    self?.askForStarIfDue()
                }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        updateVisibility()
    }

    @MainActor
    private func updateVisibility() {
        guard let w = window else { engine.state.windowVisible = false; return }
        engine.state.windowVisible = w.isVisible && w.occlusionState.contains(.visible)
    }

    // MARK: Barra de menus

    @MainActor
    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = icon(filled: false)
        item.button?.toolTip = "MacSenses"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    private func icon(filled: Bool) -> NSImage? {
        let img = NSImage(systemSymbolName: filled ? "waveform.path.ecg.rectangle.fill" : "waveform.path.ecg", accessibilityDescription: "MacSenses")
        img?.isTemplate = true
        return img
    }

    @MainActor
    private func flashIcon() {
        statusItem?.button?.image = icon(filled: true)
        flashTask?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.statusItem?.button?.image = self?.icon(filled: false) }
        flashTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: task)
    }

    @MainActor
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let toggle = NSMenuItem(title: "MacSenses ligado", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        toggle.state = engine.state.enabled ? .on : .off
        menu.addItem(toggle)
        let open = NSMenuItem(title: "Abrir o MacSenses…", action: #selector(openWindow), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        if !engine.state.isCalibrated {
            let hint = NSMenuItem(title: "Batidas: falta calibrar", action: nil, keyEquivalent: "")
            hint.isEnabled = false
            menu.addItem(hint)
        }
        menu.addItem(.separator())
        if Updates.shared.isAvailable {
            let update = NSMenuItem(title: "Procurar atualizações…", action: #selector(checkForUpdates), keyEquivalent: "")
            update.target = self
            menu.addItem(update)
        }
        let about = NSMenuItem(title: "Sobre o MacSenses", action: #selector(openAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        let signature = NSMenuItem(title: "MacSenses · by rafabittt", action: #selector(openDeveloperPage), keyEquivalent: "")
        signature.target = self
        signature.toolTip = "github.com/rafabittt"
        menu.addItem(signature)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Sair do MacSenses", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    @MainActor
    func menuDidClose(_ menu: NSMenu) { askForStarIfDue() }

    /// Pedido de estrela no GitHub (no máximo uma vez por dia, nunca no primeiro dia).
    @MainActor
    private func askForStarIfDue() {
        StarPrompt.showIfDue { [weak self] in
            guard let state = self?.engine.state else { return false }
            return state.calibration == nil && state.recordingSlot == nil
        }
    }

    /// "Procurar atualizações…" fica apagado enquanto o Sparkle está ocupado.
    @MainActor
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action == #selector(checkForUpdates) ? Updates.shared.canCheck : true
    }

    @MainActor @objc private func toggleEnabled() { engine.setEnabled(!engine.state.enabled) }
    @MainActor @objc private func openWindow() { showWindow() }
    @MainActor @objc private func checkForUpdates() { Updates.shared.checkForUpdates() }
    @MainActor @objc private func openDeveloperPage() { NSWorkspace.shared.open(Developer.profile) }

    @MainActor @objc private func openAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: Self.aboutCredits])
    }

    /// Créditos do "Sobre": fonte pequena do sistema, cores de rótulo e links de verdade.
    static var aboutCredits: NSAttributedString {
        let small = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let base: [NSAttributedString.Key: Any] = [.font: small, .foregroundColor: NSColor.secondaryLabelColor]
        let text = NSMutableAttributedString(
            string: "Batidas no corpo do MacBook, toques na tela e deslizes nas bordas do trackpad viram atalhos.\nGratuito e de código aberto (licença MIT).\n\n",
            attributes: base)
        var strong = base
        strong[.foregroundColor] = NSColor.labelColor
        text.append(NSAttributedString(string: "MacSenses · by ", attributes: strong))
        var link = strong
        link[.font] = NSFont.boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        link[.link] = Developer.profile
        text.append(NSAttributedString(string: Developer.handle, attributes: link))
        text.append(NSAttributedString(string: "\nDesenvolvido por \(Developer.name)\n", attributes: base))
        var repo = base
        repo[.link] = StarPrompt.repository
        text.append(NSAttributedString(string: "github.com/rafabittt/macsenses", attributes: repo))
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        text.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: text.length))
        return text
    }

    @MainActor
    private func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        let about = NSMenuItem(title: "Sobre o MacSenses", action: #selector(openAbout), keyEquivalent: "")
        about.target = self
        appMenu.addItem(about)
        if Updates.shared.isAvailable {
            let update = NSMenuItem(title: "Procurar atualizações…", action: #selector(checkForUpdates), keyEquivalent: "")
            update.target = self
            appMenu.addItem(update)
        }
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Esconder o MacSenses", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Sair do MacSenses", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let winItem = NSMenuItem(); main.addItem(winItem)
        let winMenu = NSMenu(title: "Janela")
        winMenu.addItem(withTitle: "Fechar", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winMenu.addItem(withTitle: "Minimizar", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = winMenu
        NSApp.mainMenu = main
    }
}

// Modo de teste visual: `MacSenses --snapshot caminho.png [--demo] [--calib] [--dark]` desenha a janela num PNG e sai.
if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 1 {
    let path = CommandLine.arguments[i + 1]
    MainActor.assumeIsolated { runSnapshot(path: path, arguments: CommandLine.arguments) }
    exit(0)
}

// `MacSenses --probe [segundos]`: liga o sensor e imprime cada batida detectada (diagnóstico no terminal).
if let i = CommandLine.arguments.firstIndex(of: "--probe") {
    let secs = CommandLine.arguments.count > i + 1 ? Double(CommandLine.arguments[i + 1]) ?? 10 : 10
    let sensor = MotionSensor(), det = TapDetector()
    det.threshold = 0.06
    var nA = 0, nG = 0
    sensor.onAccel = { t, v in nA += 1; det.feedAccel(t, v) }
    sensor.onGyro = { t, v in nG += 1; det.feedGyro(t, v) }
    det.onTap = { e in
        print(String(format: "batida t=%.3f força=%.3f g aceita=%@ %@ feats=%@", e.time, e.strength, e.accepted ? "sim" : "não",
                     e.rejectReason ?? "", e.features.map { String(format: "%.2f", $0) }.joined(separator: ",")))
    }
    print("sensor disponível:", MotionSensor.isAvailable, "· iniciou:", sensor.start())
    RunLoop.current.run(until: Date().addingTimeInterval(secs))
    print("leituras: acel \(nA) · giro \(nG) em \(secs)s")
    sensor.stop()
    exit(0)
}

// `MacSenses --trackpad [segundos]`: imprime os dedos no trackpad, os deslizes de borda e o ângulo da tampa.
if let i = CommandLine.arguments.firstIndex(of: "--trackpad") {
    let secs = CommandLine.arguments.count > i + 1 ? Double(CommandLine.arguments[i + 1]) ?? 10 : 10
    print("ângulo da tampa:", LidSensor().read().map { "\(Int($0))°" } ?? "sem leitura")
    let reader = TrackpadReader(), slider = EdgeSlider()
    var frames = 0, lastPrint = 0.0
    reader.onFrame = { touches in
        frames += 1
        for ev in slider.update(touches) { print("borda:", ev) }
        let now = Date().timeIntervalSince1970
        if now - lastPrint > 0.25, !touches.isEmpty {
            lastPrint = now
            print(touches.map { String(format: "dedo %d x=%.2f y=%.2f", $0.id, $0.x, $0.y) }.joined(separator: " | "))
        }
    }
    print("trackpad disponível:", TrackpadReader.isAvailable, "· iniciou:", reader.start())
    RunLoop.current.run(until: Date().addingTimeInterval(secs))
    reader.stop()
    print("quadros recebidos: \(frames) em \(secs)s")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
