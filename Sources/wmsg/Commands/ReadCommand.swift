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

        // Tab twice to ensure search field focus (strong modifier reset + extra delay)
        clearModifierKeys(source: nil)
        Thread.sleep(forTimeInterval: delay * 0.4)
        sendKey(keyCode: 48, modifiers: [])
        Thread.sleep(forTimeInterval: delay * 0.8)
        clearModifierKeys(source: nil)
        Thread.sleep(forTimeInterval: delay * 0.4)
        sendKey(keyCode: 48, modifiers: [])
        Thread.sleep(forTimeInterval: delay * 0.8)
        clearModifierKeys(source: nil)
        Thread.sleep(forTimeInterval: delay * 0.4)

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

            // Drop noise
            if raw.contains("struct SendCommand") || raw.contains("swift run wmsg") {
                return nil
            }

            // Keep only actual message blobs (sent/received markers)
            if raw.contains("보냈습니다") || raw.contains("받았습니다") {
                return raw
            }
            return nil
        }

        guard filtered.count >= 3 else { return false }

        let jsonItems = filtered.suffix(limit).compactMap { raw -> [String: String]? in
            return parseMessage(raw)
        }

        guard !jsonItems.isEmpty else { return false }

        if let data = try? JSONSerialization.data(withJSONObject: jsonItems, options: [.prettyPrinted]),
           let out = String(data: data, encoding: .utf8) {
            print(out)
        } else {
            print("⚠️ Failed to encode JSON")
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

    func firstRegexMatch(in text: String, pattern: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = re.firstMatch(in: text, options: [], range: range) else { return nil }
        guard let r = Range(match.range, in: text) else { return nil }
        return String(text[r])
    }

    func parseMessage(_ raw: String) -> [String: String]? {
        // Examples:
        // "내 메시지, 하이, 오전1:05, ‎‎나님께 보냈습니다."
        // "메시지, Yes, 2025년11월29일오후3:51, ‎La Casa님께 받았습니다"
        // "메시지, Hi, ... , 2025년..., ‎La Casa님께 받았습니다"

        // Strip the tail after sender marker ("님께")
        var body = raw
        if let range = raw.range(of: "님께") {
            body = String(raw[..<range.lowerBound])
        }

        let parts = body.split(separator: ",", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count >= 2 else { return nil }

        let prefix = String(parts.first ?? "")

        // Detect time using regex (Korean WhatsApp format)
        let timePattern = #"(\d{4}년\d{1,2}월\d{1,2}일)?(오전|오후)\d{1,2}:\d{2}"#
        let time = firstRegexMatch(in: body, pattern: timePattern) ?? ""

        // Build message by removing prefix, time, and trailing sender fragments
        var message = parts.dropFirst().joined(separator: ", ")
        if !time.isEmpty {
            message = message.replacingOccurrences(of: time, with: "")
        }
        // Remove trailing ", <sender>" if present
        if let senderRange = message.range(of: "님께") {
            message = String(message[..<senderRange.lowerBound])
        }
        // Also trim common sender alias fragments like ", La Casa"
        if let lastComma = message.lastIndex(of: ",") {
            let tail = message[message.index(after: lastComma)...]
            if tail.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("La Casa") {
                message = String(message[..<lastComma])
            }
        }
        message = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if message.hasSuffix(",") { message.removeLast() }


        var sender = ""
        if prefix.contains("내 메시지") {
            sender = "나"
        } else {
            // sender is last token before "님께" marker
            if let range = raw.range(of: "님께") {
                let before = String(raw[..<range.lowerBound])
                if let lastComma = before.split(separator: ",").last {
                    sender = lastComma.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }

        if sender.isEmpty { return nil }

        return [
            "time": time,
            "sender": sender,
            "message": message
        ]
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