import Foundation
import ArgumentParser
import AppKit
import Carbon.HIToolbox

struct SendCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "send",
        abstract: "Send a message to a contact",
        discussion: """
            Send a message to a WhatsApp contact.
            
            Examples:
              wmsg send "John" "Hello there!"
              wmsg send "John" "Hello" --trace
            """
    )
    
    @Argument(help: "Contact name or phone number")
    var recipient: String
    
    @Argument(help: "Message to send")
    var message: String
    
    @Flag(name: [.short, .long], help: "Enable trace logging")
    var trace: Bool = false
    
    @Flag(name: .long, help: "Just show what would be done without doing it")
    var dryRun: Bool = false
    
    @Option(name: [.short, .long], help: "Delay between actions in seconds")
    var delay: Double = 1.0
    
    @Flag(name: .long, help: "Debug mode: do not press Enter to send")
    var debugMode: Bool = false

    @Option(name: .long, help: "Max retries per stage")
    var maxRetries: Int = 5
    
    func run() throws {
        print("📤 Send Command")
        print("  To: \(recipient)")
        print("  Message: \(message)\n")
        
        // Check accessibility
        guard AccessibilityPermission.ensureGranted() else {
            AccessibilityPermission.printInstructions()
            return
        }
        
        if dryRun {
            print("🔍 Dry run - would send message to \(recipient)")
            return
        }
        
        let ax = AXActionRunner(traceEnabled: trace)
        
        do {
            let pb = NSPasteboard.general
            let clipboardBackup = pb.string(forType: .string)
            defer {
                pb.clearContents()
                if let clipboardBackup {
                    _ = pb.setString(clipboardBackup, forType: .string)
                }
            }

            let app = try WhatsAppApp()

            let activated = runStage("activate-whatsapp", retries: maxRetries) {
                app.process?.activate(options: [.activateIgnoringOtherApps])
                Thread.sleep(forTimeInterval: delay)
                traceLog("Activated WhatsApp")
                traceFocused(app)
                return ensureWhatsAppFront(app)
            }
            guard activated else { return }

            let openedNewChat = runStage("open-new-chat", retries: maxRetries) {
                guard ensureWhatsAppFront(app) else { return false }
                print("🔨 Opening new chat (Cmd+N)...")
                sendKey(keyCode: 45, modifiers: .command)
                Thread.sleep(forTimeInterval: delay * 2)
                if let focused = waitForFocusedElement(app: app, ax: ax, timeout: delay * 3) {
                    traceElement(focused, label: "focused-after-cmdN")
                    return true
                }
                return false
            }
            guard openedNewChat else { return }

            let recipientTyped = runStage("type-recipient", retries: maxRetries) {
                guard ensureWhatsAppFront(app) else { return false }
                print("🔍 Typing recipient name: \(recipient)")

                // As requested: after Cmd+N, press Tab twice to activate search field
                // Hard block for accidental Cmd+Tab: clear modifiers + extra settle
                clearModifierKeys(source: nil)
                Thread.sleep(forTimeInterval: delay * 0.4)
                sendKey(keyCode: 48, modifiers: []) // Tab
                Thread.sleep(forTimeInterval: delay * 0.8)
                clearModifierKeys(source: nil)
                Thread.sleep(forTimeInterval: delay * 0.4)
                sendKey(keyCode: 48, modifiers: []) // Tab
                Thread.sleep(forTimeInterval: delay * 0.8)
                clearModifierKeys(source: nil)
                Thread.sleep(forTimeInterval: delay * 0.4)

                if let focused = app.focusedElement() {
                    traceElement(focused, label: "focused-after-tabx2")
                    _ = ax.focusWithVerification(focused, label: "search field")
                }

                // clear field best-effort then paste/type
                sendKey(keyCode: 0, modifiers: .command) // Cmd+A
                Thread.sleep(forTimeInterval: 0.1)

                let pasteOk = pasteString(recipient)
                if !pasteOk {
                    typeString(recipient)
                }
                Thread.sleep(forTimeInterval: delay)

                var looksEntered = recipientLooksEntered(app, recipient: recipient)
                if !looksEntered {
                    traceLog("recipient not detected after paste/type; trying osascript keystroke")
                    _ = systemKeystroke(recipient)
                    Thread.sleep(forTimeInterval: delay)
                    looksEntered = recipientLooksEntered(app, recipient: recipient)
                }

                traceFocused(app)
                return looksEntered
            }
            guard recipientTyped else { return }

            let chatOpened = runStage("open-chat", retries: maxRetries) {
                guard ensureWhatsAppFront(app) else { return false }
                print("⏎↹⏎ Opening chat (Enter → Tab → Enter)...")

                sendKey(keyCode: 36, modifiers: []) // Enter
                Thread.sleep(forTimeInterval: delay * 1.2)
                sendKey(keyCode: 48, modifiers: []) // Tab (NOT Cmd+Tab)
                Thread.sleep(forTimeInterval: delay * 1.2)
                sendKey(keyCode: 36, modifiers: []) // Enter

                // settle time for WhatsApp UI transition
                Thread.sleep(forTimeInterval: delay * 2.5)

                traceFocused(app)
                if let focused = app.focusedElement(),
                   focused.role == "AXTextField",
                   let value = focused.stringValue,
                   !value.isEmpty,
                   value.contains(recipient) {
                    print("⚠️ Still focused on search field")
                    return false
                }

                if app.findMessageInput() != nil { return true }
                if let focused = app.focusedElement(), focused.role != "AXTextField" { return true }
                return false
            }
            guard chatOpened else {
                print("❌ Chat open failed after \(maxRetries) retries.")
                return
            }

            let messageTyped = runStage("type-message", retries: maxRetries) {
                guard ensureWhatsAppFront(app) else { return false }
                // Do NOT send Esc here; on WhatsApp it can close overlay/chat depending on state.
                print("⌨️ Typing message...")
                if let input = app.findMessageInput() {
                    traceElement(input, label: "message-input")
                    _ = ax.focusWithVerification(input, label: "message input")
                } else {
                    traceLog("findMessageInput returned nil; fallback to current focus")
                    traceFocused(app)
                }

                // clear composer and paste requested message
                sendKey(keyCode: 0, modifiers: .command) // Cmd+A
                Thread.sleep(forTimeInterval: 0.08)
                let ok = pasteString(message)
                if !ok {
                    typeString(message)
                }
                Thread.sleep(forTimeInterval: delay)

                // Verify composer contains the intended message before send stage
                let looks = messageLooksEntered(app, message: message)
                traceLog("message-verify=\(looks)")
                if !looks {
                    traceLog("message verify failed; fallback typing exact message")
                    sendKey(keyCode: 0, modifiers: .command) // Cmd+A
                    Thread.sleep(forTimeInterval: 0.08)
                    typeString(message)
                    Thread.sleep(forTimeInterval: delay * 0.5)
                }
                return messageLooksEntered(app, message: message)
            }
            guard messageTyped else { return }

            if debugMode {
                print("🧪 Debug mode: skipping Enter send")
                print("✅ Message typed (not sent)")
                return
            }

            let sent = runStage("send-enter", retries: maxRetries) {
                guard ensureWhatsAppFront(app) else { return false }
                print("📤 Sending message...")
                // Try both Return and Keypad Enter for WhatsApp variants
                sendKey(keyCode: 36, modifiers: []) // Return
                Thread.sleep(forTimeInterval: delay * 0.5)
                sendKey(keyCode: 76, modifiers: []) // Keypad Enter
                Thread.sleep(forTimeInterval: delay)

                // Best-effort fallback: press send button if discoverable
                if let sendButton = app.findSendButton() {
                    _ = try? sendButton.press()
                    Thread.sleep(forTimeInterval: delay * 0.5)
                }
                return true
            }
            if sent { print("✅ Message sent!") }
        } catch {
            print("❌ Error: \(error)")
        }
    }
    
    func runStage(_ name: String, retries: Int, action: () -> Bool) -> Bool {
        let total = max(1, retries)
        for attempt in 1...total {
            traceLog("stage=\(name) attempt=\(attempt)")
            if action() {
                traceLog("stage=\(name) success")
                return true
            }
            traceLog("stage=\(name) failed")
            Thread.sleep(forTimeInterval: delay)
        }
        print("❌ Stage failed: \(name) (retries=\(total))")
        return false
    }

    func ensureWhatsAppFront(_ app: WhatsAppApp) -> Bool {
        // Prefer launching/bringing forward via `open -a WhatsApp.app`
        launchWhatsAppViaOpen()
        Thread.sleep(forTimeInterval: delay * 0.25)

        // Keep activate as secondary fallback
        app.process?.activate(options: [.activateIgnoringOtherApps])
        Thread.sleep(forTimeInterval: delay * 0.3)

        guard let current = NSWorkspace.shared.frontmostApplication,
              let wa = app.process else {
            traceLog("front-check: missing current or wa process")
            return false
        }

        let ok = current.processIdentifier == wa.processIdentifier
        traceLog("front-check: current=\(current.localizedName ?? "?") ok=\(ok)")
        return ok
    }

    func launchWhatsAppViaOpen() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-a", "WhatsApp.app"]
        do {
            try p.run()
            p.waitUntilExit()
            traceLog("open -a WhatsApp.app exit=\(p.terminationStatus)")
        } catch {
            traceLog("open -a failed: \(error)")
        }
    }

    // Wait for focused element
    func waitForFocusedElement(app: WhatsAppApp, ax: AXActionRunner, timeout: TimeInterval) -> UIElement? {
        var focused: UIElement?
        _ = ax.waitUntil(label: "focused element", timeout: timeout) {
            focused = app.focusedElement()
            return focused != nil
        }
        return focused
    }

    func traceLog(_ msg: String) {
        guard trace else { return }
        print("[trace] \(msg)")
    }

    func traceFocused(_ app: WhatsAppApp) {
        guard trace else { return }
        guard let focused = app.focusedElement() else {
            print("[trace] focused=nil")
            return
        }
        traceElement(focused, label: "focused")
    }

    func traceElement(_ element: UIElement, label: String) {
        guard trace else { return }
        let role = element.role ?? "nil"
        let title = element.title ?? ""
        let desc = element.description ?? ""
        let value = element.stringValue ?? ""
        let valueShort = value.count > 80 ? String(value.prefix(80)) + "…" : value
        print("[trace] \(label) role=\(role) title=\(title) desc=\(desc) value=\(valueShort)")
    }

    func recipientLooksEntered(_ app: WhatsAppApp, recipient: String) -> Bool {
        if let f = app.focusedElement(), let v = f.stringValue, !v.isEmpty {
            if v.lowercased().contains(recipient.lowercased()) { return true }
        }
        return app.containsStaticText(recipient)
    }

    func messageLooksEntered(_ app: WhatsAppApp, message: String) -> Bool {
        guard let f = app.focusedElement(), let v = f.stringValue else { return false }
        let normV = v.trimmingCharacters(in: .whitespacesAndNewlines)
        let normM = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return !normV.isEmpty && normV == normM
    }

    func systemKeystroke(_ text: String) -> Bool {
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "tell application \"System Events\" to keystroke \"\(escaped)\""
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0
        } catch {
            traceLog("osascript keystroke failed: \(error)")
            return false
        }
    }
    
    // Helper function to send keyboard shortcut
    func sendKey(keyCode: Int, modifiers: NSEvent.ModifierFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        let key = CGKeyCode(keyCode)

        // clear any potentially stuck modifiers before non-modified keys
        if modifiers.isEmpty {
            clearModifierKeys(source: source)
        }

        if modifiers.isEmpty {
            // Simple key press
            let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        } else {
            // Key with modifiers (like Cmd)
            var flags: CGEventFlags = []
            if modifiers.contains(.command) {
                flags.insert(.maskCommand)
            }
            if modifiers.contains(.shift) {
                flags.insert(.maskShift)
            }
            if modifiers.contains(.option) {
                flags.insert(.maskAlternate)
            }
            if modifiers.contains(.control) {
                flags.insert(.maskControl)
            }

            let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
            down?.flags = flags
            up?.flags = flags
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)

            // release modifiers explicitly to avoid accidental Cmd+Tab style events
            clearModifierKeys(source: source)
        }
    }

    func clearModifierKeys(source: CGEventSource?) {
        // left command, shift, option, control key-up events
        [55, 56, 58, 59].forEach { code in
            let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: false)
            up?.post(tap: .cghidEventTap)
        }
        // short settle to ensure modifiers are released before next key
        Thread.sleep(forTimeInterval: 0.05)
    }
    
    func pasteString(_ text: String) -> Bool {
        let pb = NSPasteboard.general
        pb.clearContents()
        guard pb.setString(text, forType: .string) else { return false }
        sendKey(keyCode: 9, modifiers: .command) // Cmd+V
        // Give target app enough time to consume clipboard before any later restore.
        Thread.sleep(forTimeInterval: 0.35)
        return true
    }

    // Helper function to type a string
    func typeString(_ text: String) {
        for char in text {
            let source = CGEventSource(stateID: .hidSystemState)
            if let unicode = char.unicodeScalars.first?.value {
                let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
                let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
                down?.keyboardSetUnicodeString(stringLength: 1, unicodeString: [UniChar(unicode)])
                up?.keyboardSetUnicodeString(stringLength: 1, unicodeString: [UniChar(unicode)])
                down?.post(tap: .cghidEventTap)
                up?.post(tap: .cghidEventTap)
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
    }
}