import Foundation
import ArgumentParser

struct ChatsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "chats",
        abstract: "List recent chats"
    )
    
    @Option(name: .short, help: "Maximum number of chats to show")
    var limit: Int = 10
    
    func run() throws {
        print("💬 Recent Chats\n")
        
        // Check accessibility
        guard AccessibilityPermission.ensureGranted() else {
            AccessibilityPermission.printInstructions()
            return
        }
        
        let app = try WhatsAppApp()
        
        guard let chatList = app.findChatList() else {
            print("❌ Could not find chat list")
            return
        }
        
        let cells = chatList.findChildren(role: "AXCell")
        
        if cells.isEmpty {
            print("No chats found or unable to access chat list")
            return
        }
        
        print("Found \(cells.count) chat items\n")
        
        for (index, cell) in cells.prefix(limit).enumerated() {
            // Get chat name from static text
            let texts = cell.findChildren(role: "AXStaticText")
            let name = texts.first?.stringValue ?? "Unknown"
            print("  \(index + 1). \(name)")
        }
        
        if cells.count > limit {
            print("\n  ... and \(cells.count - limit) more")
        }
    }
}