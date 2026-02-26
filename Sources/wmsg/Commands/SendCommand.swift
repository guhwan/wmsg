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
    
    @Flag(name: .short, help: "Enable trace logging")
    var trace: Bool = false
    
    @Flag(name: .long, help: "Just show what would be done without doing it")
    var dryRun: Bool = false
    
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
            app.process?.activate(options: [])
            Thread.sleep(forTimeInterval: 0.3)
            
            // Method 1: Try using Cmd+N to open new chat
            print("🔨 Opening new chat (Cmd+N)...")
            sendKey(keyCode: 45, modifiers: .command) // Cmd+N
            Thread.sleep(forTimeInterval: 0.5)
            
            // Now we should have a search field focused
            // Type the recipient name
            print("🔍 Typing recipient name: \(recipient)")
            typeString(recipient)
            Thread.sleep(forTimeInterval: 0.5)
            
            // Press Down arrow to select first result
            print("⬇️ Selecting first result...")
            sendKey(keyCode: 125, modifiers: []) // Down arrow
            Thread.sleep(forTimeInterval: 0.3)
            
            // Press Enter to open chat
            print("⏎ Opening chat...")
            sendKey(keyCode: 36, modifiers: []) // Enter
            Thread.sleep(forTimeInterval: 0.5)
            
            // Now type the message
            print("⌨️ Typing message...")
            typeString(message)
            Thread.sleep(forTimeInterval: 0.3)
            
            // Press Enter to send
            print("📤 Sending message...")
            sendKey(keyCode: 36, modifiers: []) // Enter
            Thread.sleep(forTimeInterval: 0.3)
            
            print("✅ Message sent!")
            
        } catch {
            print("❌ Error: \(error)")
        }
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
                Thread.sleep(forTimeInterval: 0.01)
            }
        }
    }
}