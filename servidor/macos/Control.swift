import AppKit

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let action = Bundle.main.object(forInfoDictionaryKey: "LinkShieldAction") as? String ?? ""
    private let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/LinkShield Demo", isDirectory: true)
    private let headline = NSTextField(labelWithString: "")
    private let message = NSTextField(wrappingLabelWithString: "")
    private let address = NSTextField(labelWithString: "")
    private let progress = NSProgressIndicator()
    private let close = NSButton(title: "Cerrar", target: nil, action: nil)
    private var window: NSWindow!
    private var finished = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        makeWindow()
        run()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        if finished {
            finished = false
            headline.stringValue = action == "start" ? "Iniciando demo" : "Deteniendo demo"
            message.stringValue = "Ubuntu · iPhone · Galaxy S25 Ultra"
            address.stringValue = ""
            close.isEnabled = false
            progress.isHidden = false
            progress.startAnimation(nil)
            run()
        }
        return true
    }

    private func makeWindow() {
        let start = action == "start"
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 470, height: 214),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.delegate = self
        window.title = "LinkShield AI"
        window.isReleasedWhenClosed = false
        let content = window.contentView!
        let image = NSImageView(image: NSApp.applicationIconImage)
        image.frame = NSRect(x: 27, y: 125, width: 61, height: 61)
        content.addSubview(image)

        headline.stringValue = start ? "Iniciando demo" : "Deteniendo demo"
        headline.font = .systemFont(ofSize: 21, weight: .semibold)
        headline.frame = NSRect(x: 105, y: 154, width: 331, height: 27)
        content.addSubview(headline)

        message.stringValue = "Ubuntu · iPhone · Galaxy S25 Ultra"
        message.font = .systemFont(ofSize: 13)
        message.textColor = .secondaryLabelColor
        message.frame = NSRect(x: 106, y: 102, width: 328, height: 43)
        content.addSubview(message)

        address.isSelectable = true
        address.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        address.frame = NSRect(x: 106, y: 72, width: 327, height: 22)
        content.addSubview(address)

        progress.style = .spinning
        progress.controlSize = .small
        progress.frame = NSRect(x: 27, y: 31, width: 17, height: 17)
        progress.startAnimation(nil)
        content.addSubview(progress)

        close.target = self
        close.action = #selector(dismiss)
        close.bezelStyle = .rounded
        close.keyEquivalent = "\r"
        close.isEnabled = false
        close.frame = NSRect(x: 352, y: 25, width: 87, height: 30)
        content.addSubview(close)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func run() {
        DispatchQueue.global(qos: .userInitiated).async {
            let label = "cl.linkshield.control.\(ProcessInfo.processInfo.processIdentifier).\(UUID().uuidString)"
            let domain = "gui/\(getuid())"
            let job = self.directory.appendingPathComponent(label, isDirectory: true)
            let log = job.appendingPathComponent("output.log")
            let result = job.appendingPathComponent("result")
            let plist = job.appendingPathComponent("control.plist")
            let script = self.directory.appendingPathComponent("control.sh")
            let shell = #"""
                umask 077
                "$1" "$2" > "$3" 2>&1
                code=$?
                printf '%s\n' "$code" > "$4.tmp"
                mv "$4.tmp" "$4"
                exit "$code"
                """#
            defer {
                _ = self.launchctl(["bootout", "\(domain)/\(label)"])
                if let data = try? Data(contentsOf: log) {
                    try? data.write(to: self.directory.appendingPathComponent("\(self.action).log"), options: .atomic)
                }
                try? FileManager.default.removeItem(at: job)
            }
            do {
                try FileManager.default.createDirectory(at: job, withIntermediateDirectories: false,
                                                        attributes: [.posixPermissions: 0o700])
                let configuration: [String: Any] = [
                    "Label": label, "RunAtLoad": true, "KeepAlive": false, "AbandonProcessGroup": true,
                    "ProgramArguments": ["/bin/bash", "-c", shell, "linkshield-control",
                                         script.path, self.action, log.path, result.path],
                ]
                let data = try PropertyListSerialization.data(fromPropertyList: configuration, format: .xml, options: 0)
                try data.write(to: plist, options: .atomic)
                guard self.launchctl(["bootstrap", domain, plist.path]) else { throw CocoaError(.executableLoad) }
            } catch {
                DispatchQueue.main.async { self.finish(success: false, detail: "El control de LinkShield no pudo abrirse.") }
                return
            }

            var lastMessage = ""
            var consumed = 0
            var success = false
            for _ in 0..<1_440 {
                if let output = try? String(contentsOf: log, encoding: .utf8) {
                    let lines = output.split(separator: "\n", omittingEmptySubsequences: false).dropLast()
                    for entry in lines.dropFirst(consumed) {
                        let line = String(entry)
                        if self.isStatus(line) {
                            lastMessage = line
                            DispatchQueue.main.async { self.update(line) }
                        }
                    }
                    consumed = lines.count
                }
                if let code = try? String(contentsOf: result, encoding: .utf8) {
                    success = code.trimmingCharacters(in: .whitespacesAndNewlines) == "0"
                    break
                }
                Thread.sleep(forTimeInterval: 0.25)
            }
            let succeeded = success
            let detail = succeeded || lastMessage.isEmpty ? nil : lastMessage
            DispatchQueue.main.async { self.finish(success: succeeded, detail: detail) }
        }
    }

    private func launchctl(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func isStatus(_ line: String) -> Bool {
        let prefixes = ["Iniciando", "Preparando", "Esperando", "Abriendo", "Configurando", "Cerrando",
                        "Apagando", "Comprobando", "Configura", "Dirección", "Ubuntu", "La API", "Los emuladores", "Ya hay", "UTM"]
        return prefixes.contains { line.hasPrefix($0) }
    }

    private func update(_ line: String) {
        if line.hasPrefix("Dirección"), let url = line.split(separator: " ").last {
            address.stringValue = String(url)
        } else {
            message.stringValue = line
        }
    }

    private func finish(success: Bool, detail: String?) {
        finished = true
        progress.stopAnimation(nil)
        progress.isHidden = true
        close.isEnabled = true
        if success {
            headline.stringValue = action == "start" ? "Demo lista" : "Demo detenida"
            if !address.stringValue.isEmpty {
                message.stringValue = "Dirección de la API para tu teléfono en esta Wi-Fi"
            }
        } else {
            headline.stringValue = "Revisa el estado de la demo"
            message.stringValue = detail ?? "Vuelve a abrir el control cuando LinkShield esté disponible."
        }
    }

    @objc private func dismiss() { NSApp.terminate(nil) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { finished }
    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        finished ? .terminateNow : .terminateCancel
    }
}

let controller = Controller()
NSApplication.shared.delegate = controller
NSApplication.shared.run()
