import Foundation
import ArgumentParser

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
    
    @Option(name: .short, help: "Maximum number of messages to show")
    var limit: Int = 20
    
    func run() throws {
        print("📥 Reading messages from: \(recipient)\n")
        
        // Check accessibility
        guard AccessibilityPermission.ensureGranted() else {
            AccessibilityPermission.printInstructions()
            return
        }
        
        let app = try WhatsAppApp()
        
        // Find the chat
        print("🔍 Searching for chat: \(recipient)")
        
        // First try to find existing chat
        guard let chat = app.findChat(named: recipient) else {
            print("❌ Chat not found: \(recipient)")
            return
        }
        
        // Open the chat
        try chat.press()
        Thread.sleep(forTimeInterval: 0.5)
        
        // Now find the chat content area
        // This is complex - need to find the message area
        guard let window = app.mainWindow else {
            print("❌ Could not get window")
            return
        }
        
        // Look for scroll area with messages
        let scrollAreas = window.findChildren(role: "AXScrollArea")
        
        for area in scrollAreas {
            // Check if this looks like a message area
            let staticTexts = area.findChildren(role: "AXStaticText")
            
            if staticTexts.count > 3 {
                // This is likely the message area
                print("�_messages:")
                print("")
                
                for (index, text) in staticTexts.prefix(limit).enumerated() {
                    if let value = text.stringValue, !value.isEmpty {
                        let truncated = value.count > 100 ? String(value.prefix(100)) + "..." : value
                        print("  [\(index + 1)] \(truncated)")
                    }
                }
                return
            }
        }
        
        print("⚠️  Could not find message content area")
        print("   Try using 'wmsg inspect' to explore the UI structure")
    }
}