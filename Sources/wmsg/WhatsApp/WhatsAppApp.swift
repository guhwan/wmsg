import Foundation
import ApplicationServices
import AppKit

// MARK: - WhatsApp App
class WhatsAppApp {
    var mainWindow: UIElement?
    var process: NSRunningApplication?
    
    init() throws {
        // Find WhatsApp process using bundle identifier
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "net.whatsapp.WhatsApp")
        guard let whatsapp = runningApps.first else {
            throw WhatsAppError.appNotRunning
        }
        self.process = whatsapp
        
        // Get main window
        let appElement = AXUIElementCreateApplication(whatsapp.processIdentifier)
        self.mainWindow = UIElement(appElement)
    }
    
    func ensureWindow(timeout: TimeInterval = 2.0) -> UIElement? {
        guard let window = mainWindow else { return nil }
        
        // Verify window is ready
        if window.children.count > 0 {
            return window
        }
        return nil
    }
    
    // Find ALL elements recursively (debug helper)
    func findAllElements() -> [(role: String, description: String?)] {
        guard let window = mainWindow else { return [] }
        
        var results: [(String, String?)] = []
        
        func search(_ element: UIElement) {
            if let role = element.role {
                results.append((role, element.description))
            }
            for child in element.children {
                search(child)
            }
        }
        
        search(window)
        return results
    }
    
    // Find chat list (left panel) - look for buttons (chat items)
    func findChatList() -> UIElement? {
        guard let window = mainWindow else { return nil }
        
        // Chat list is typically buttons on the left side
        // Based on inspection, there are multiple buttons
        return window.findChild(role: "AXGroup")
    }
    
    // Find search field - look for text field in the chat list area
    func findSearchField() -> UIElement? {
        guard let window = mainWindow else { return nil }
        
        // Search for text field anywhere in the window
        return window.findChild(role: "AXTextField")
    }
    
    // Find message input text area (right panel)
    func findMessageInput() -> UIElement? {
        guard let window = mainWindow else { return nil }
        
        // Message input is a text area in the chat content area
        // Look for any AXTextArea
        if let textArea = window.findChild(role: "AXTextArea") {
            return textArea
        }
        
        // Fallback: try AXTextField (some apps use text field for input)
        return window.findChild(role: "AXTextField")
    }
    
    // Find send button - look for button near text input
    func findSendButton() -> UIElement? {
        guard let window = mainWindow else { return nil }
        
        // Send button is typically an AXButton
        // Could be in the toolbar or near message input
        let buttons = window.findChildren(role: "AXButton")
        
        // First button might be send or attachment
        for button in buttons {
            let desc = button.description?.lowercased() ?? ""
            let title = button.title?.lowercased() ?? ""
            if desc.contains("send") || title.contains("send") || 
               desc.contains("보내기") || desc.contains("attachment") {
                return button
            }
        }
        
        // Fallback: return first button
        return buttons.first
    }
    
    // Find chat by name - search through buttons/list items
    func findChat(named name: String) -> UIElement? {
        guard let window = mainWindow else { return nil }
        
        // Look for buttons that might represent chat items
        let buttons = window.findChildren(role: "AXButton")
        
        for button in buttons {
            // Check button title or description for chat name
            let title = button.title?.lowercased() ?? ""
            let desc = button.description?.lowercased() ?? ""
            
            if title.contains(name.lowercased()) || desc.contains(name.lowercased()) {
                return button
            }
        }
        
        // Also check static text for chat names
        let staticTexts = window.findChildren(role: "AXStaticText")
        for text in staticTexts {
            let value = text.stringValue?.lowercased() ?? ""
            if value.contains(name.lowercased()) && value.count < 50 {
                // This might be a chat name
                // Find parent button
                return text
            }
        }
        
        return nil
    }
}

// MARK: - Errors
enum WhatsAppError: Error {
    case appNotRunning
    case windowNotFound
    case chatNotFound
    case inputFieldNotFound
    case sendFailed
}