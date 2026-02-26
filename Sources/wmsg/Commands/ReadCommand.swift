import Foundation
import ArgumentParser
import AppKit
import Carbon.HIToolbox

struct ReadCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "read",
        abstract: "Read messages from a chat",
        discussion: """
            Read messages from a specific chat.
            
            Examples:
              wmsg read "John" --limit 10
              wmsg read "John" --limit 50
            """
    )
    
    @Argument(help: "Contact name or chat name")
    var recipient: String
    
    @Option(name: [.short, .long], help: "Maximum number of messages to show")
    var limit: Int = 20

    @Option(name: [.short, .long], help: "Delay between actions in seconds")
    var delay: Double = 1.0
    
    func run() throws {
        print("📥 Reading messages from: \(recipient)\n")
        
        // Check accessibility
        guard AccessibilityPermission.ensureGranted() else {
            AccessibilityPermission.printInstructions()
            return
        }
        
        // Ensure WhatsApp is open and frontmost
        launchWhatsAppViaOpen()
        Thread.sleep(forTimeInterval: delay * 0.4)

        let app = try WhatsAppApp()
        app.process?.activate(options: [.activateIgnoringOtherApps])
        Thread.sleep(forTimeInterval: delay)

        print("🔍 Opening chat: \(recipient)")

        // Open new chat (Cmd+N), focus search, type recipient, open chat (match SendCommand)
        sendKey(keyCode: 45, modifiers: .command) // Cmd+N
        Thread.sleep(forTimeInterval: delay * 2)

        // Tab twice to ensure search field focus (with modifier hard reset)
        clearModifierKeys(source: nil)
        Thread.sleep(forTimeInterval: delay * 0.2)
        sendKey(keyCode: 48, modifiers: [])
        Thread.sleep(forTimeInterval: delay * 0.35)
        clearModifierKeys(source: nil)
        Thread.sleep(forTimeInterval: delay * 0.2)
        sendKey(keyCode: 48, modifiers: [])
        Thread.sleep(forTimeInterval: delay * 0.5)

        // Clear + paste recipient
        sendKey(keyCode: 0, modifiers: .command) // Cmd+A
        Thread.sleep(forTimeInterval: 0.1)
        _ = pasteString(recipient)
        Thread.sleep(forTimeInterval: delay)

        // Open chat: Enter → Tab → Enter (match SendCommand)
        sendKey(keyCode: 36, modifiers: [])
        Thread.sleep(forTimeInterval: delay * 1.2)
        sendKey(keyCode: 48, modifiers: [])
        Thread.sleep(forTimeInterval: delay * 1.2)
        sendKey(keyCode: 36, modifiers: [])
        Thread.sleep(forTimeInterval: delay * 2.5)
        
        // Now find the chat content area
        // This is complex - need to find the message area
        guard let window = app.ensureWindow() else {
            print("❌ Could not get window")
            return
        }
        
        // 1) Try scroll areas (preferred)
        let scrollAreas = window.findChildren(role: "AXScrollArea")
        for area in scrollAreas {
            let staticTexts = area.findChildren(role: "AXStaticText")
            if staticTexts.count > 3 {
                if printMessages(from: staticTexts, limit: limit) { return }
            }
        }

        // 2) Fallback: search all static texts in window
        let allTexts = window.findChildren(role: "AXStaticText")
        if printMessages(from: allTexts, limit: limit) { return }

        print("⚠️  Could not find message content area")
        print("   Try using 'wmsg inspect' to explore the UI structure")
    }

    func printMessages(from texts: [UIElement], limit: Int) -> Bool {
        let ignore = [
            "이름 또는 번호 검색",
            "Search name or number",
            "메시지 작성",
            "Type a message",
            "WhatsApp",
            "개인적인 메시지는 종단간 암호화",
        ]

        let filtered = texts.compactMap { el -> String? in
            let raw = (el.description ?? el.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { return nil }
            if ignore.contains(where: { raw.localizedCaseInsensitiveContains($0) }) { return nil }
            if raw.count <= 1 { return nil }

            // Only keep actual message blobs (drop headers/other chats)
            if raw.contains("내 메시지") {
                return extractMessageBody(raw, prefix: "내 메시지")
            }
            if raw.contains("메시지") {
                // received messages often include "메시지, ... 님께 받았습니다"
                return extractMessageBody(raw, prefix: "메시지")
            }

            // Drop noise
            if raw.contains("struct SendCommand") || raw.contains("swift run wmsg") {
                return nil
            }
            return nil
        }

        guard filtered.count >= 3 else { return false }

        print("📨 Messages:")
        print("")
        for (idx, msg) in filtered.suffix(limit).enumerated() {
            let truncated = msg.count > 160 ? String(msg.prefix(160)) + "..." : msg
            print("  [\(idx + 1)] \(truncated)")
        }
        return true
    }

    func extractMessageBody(_ raw: String, prefix: String) -> String? {
        let parts = raw.split(separator: ",", maxSplits: 3, omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count >= 2 else { return nil }
        let body = String(parts[1])
        return body.isEmpty ? nil : body
    }

    // Helpers
    func launchWhatsAppViaOpen() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-a", "WhatsApp.app"]
        try? p.run()
        p.waitUntilExit()
    }

    func sendKey(keyCode: Int, modifiers: NSEvent.ModifierFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)
        let key = CGKeyCode(keyCode)

        if modifiers.isEmpty {
            clearModifierKeys(source: source)
        }

        if modifiers.isEmpty {
            let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        } else {
            var flags: CGEventFlags = []
            if modifiers.contains(.command) { flags.insert(.maskCommand) }
            if modifiers.contains(.shift) { flags.insert(.maskShift) }
            if modifiers.contains(.option) { flags.insert(.maskAlternate) }
            if modifiers.contains(.control) { flags.insert(.maskControl) }

            let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
            down?.flags = flags
            up?.flags = flags
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
            clearModifierKeys(source: source)
        }
    }

    func clearModifierKeys(source: CGEventSource?) {
        [55, 56, 58, 59].forEach { code in
            let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: false)
            up?.post(tap: .cghidEventTap)
        }
        Thread.sleep(forTimeInterval: 0.05)
    }

    func pasteString(_ text: String) -> Bool {
        let pb = NSPasteboard.general
        pb.clearContents()
        guard pb.setString(text, forType: .string) else { return false }
        sendKey(keyCode: 9, modifiers: .command) // Cmd+V
        Thread.sleep(forTimeInterval: 0.25)
        return true
    }
}