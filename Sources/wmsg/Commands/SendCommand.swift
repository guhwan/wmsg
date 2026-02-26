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
            // Get WhatsApp and ensure it's active
            let app = try WhatsAppApp()
            
            // Activate WhatsApp
            app.process?.activate(options: [.activateIgnoringOtherApps])
            Thread.sleep(forTimeInterval: delay)
            traceLog("Activated WhatsApp")
            traceFocused(app)
            
            // Open new chat with Cmd+N
            print("🔨 Opening new chat (Cmd+N)...")
            sendKey(keyCode: 45, modifiers: .command) // Cmd+N
            Thread.sleep(forTimeInterval: delay * 2)
            
            // Wait for search field focus
            print("🔍 Typing recipient name: \(recipient)")
            if let focused = waitForFocusedElement(app: app, ax: ax, timeout: delay * 5) {
                traceElement(focused, label: "focused-after-cmdN")
                _ = ax.focusWithVerification(focused, label: "search field")
                if !pasteString(recipient) {
                    traceLog("paste recipient failed; fallback typing")
                    typeString(recipient)
                }
            } else {
                traceLog("No focused element after Cmd+N; fallback typing")
                if !pasteString(recipient) {
                    typeString(recipient)
                }
            }
            Thread.sleep(forTimeInterval: delay * 2)
            traceFocused(app)
            
            // Select first result + open chat (with retry)
            print("⬇️ Selecting first result...")
            sendKey(keyCode: 125, modifiers: []) // Down arrow
            Thread.sleep(forTimeInterval: delay)
            
            print("⏎ Opening chat...")
            var openedChat = false
            for attempt in 1...3 {
                sendKey(keyCode: 36, modifiers: []) // Enter
                Thread.sleep(forTimeInterval: delay)
                sendKey(keyCode: 36, modifiers: []) // Enter again (IME/selection confirm)
                Thread.sleep(forTimeInterval: delay * 2)
                
                traceLog("open-chat attempt=\(attempt)")
                traceFocused(app)
                if let focused = app.focusedElement(),
                   let value = focused.stringValue,
                   !value.isEmpty,
                   value.contains(recipient) {
                    print("⚠️ Still focused on search field (attempt \(attempt))")
                    continue
                }
                openedChat = true
                break
            }
            
            if !openedChat {
                print("❌ Chat open failed: still in search field. (recipient=\(recipient))")
                print("   Tip: try a shorter name or exact WhatsApp contact name.")
                return
            }
            
            // Close potential search overlay and type message via paste
            sendKey(keyCode: 53, modifiers: []) // Esc
            Thread.sleep(forTimeInterval: delay * 0.5)

            print("⌨️ Typing message...")
            if let input = app.findMessageInput() {
                traceElement(input, label: "message-input")
                _ = ax.focusWithVerification(input, label: "message input")
            } else {
                traceLog("findMessageInput returned nil; fallback to current focus")
                traceFocused(app)
            }

            if !pasteString(message) {
                traceLog("paste message failed; fallback typing")
                typeString(message)
            }
            Thread.sleep(forTimeInterval: delay)
            
            if debugMode {
                print("🧪 Debug mode: skipping Enter send")
                print("✅ Message typed (not sent)")
                return
            }
            
            // Press Enter to send
            print("📤 Sending message...")
            sendKey(keyCode: 36, modifiers: []) // Enter
            Thread.sleep(forTimeInterval: delay)
            
            print("✅ Message sent!")
            
        } catch {
            print("❌ Error: \(error)")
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
    
    // Helper function to send keyboard shortcut
    func sendKey(keyCode: Int, modifiers: NSEvent.ModifierFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        let key = CGKeyCode(keyCode)
        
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
            
            let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
            down?.flags = flags
            up?.flags = flags
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        }
    }
    
    func pasteString(_ text: String) -> Bool {
        let pb = NSPasteboard.general
        let previous = pb.string(forType: .string)
        pb.clearContents()
        guard pb.setString(text, forType: .string) else { return false }
        sendKey(keyCode: 9, modifiers: .command) // Cmd+V
        Thread.sleep(forTimeInterval: 0.12)

        // restore clipboard best-effort
        pb.clearContents()
        if let previous {
            _ = pb.setString(previous, forType: .string)
        }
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