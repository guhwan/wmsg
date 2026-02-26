import Foundation
import ApplicationServices
import AppKit

// MARK: - WhatsApp App
class WhatsAppApp {
    private let appElement: UIElement
    var mainWindow: UIElement?
    var process: NSRunningApplication?
    
    init() throws {
        // Find WhatsApp process using bundle identifier
        var runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "net.whatsapp.WhatsApp")

        // Auto-launch if not running: open -a WhatsApp.app
        if runningApps.isEmpty {
            try Self.launchWhatsApp()
            Thread.sleep(forTimeInterval: 1.5)
            runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "net.whatsapp.WhatsApp")
        }

        guard let whatsapp = runningApps.first else {
            throw WhatsAppError.appNotRunning
        }
        self.process = whatsapp
        
        // Application AX element
        self.appElement = UIElement(AXUIElementCreateApplication(whatsapp.processIdentifier))
        self.mainWindow = appElement.findChild(role: "AXWindow")
    }

    private static func launchWhatsApp() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "WhatsApp.app"]
        try process.run()
    }
    
    func ensureWindow(timeout: TimeInterval = 2.0) -> UIElement? {
        // Always refresh from focused window first (UI can change after Cmd+N/open-chat)
        var focusedWindowValue: CFTypeRef?
        AXUIElementCopyAttributeValue(appElement.element, kAXFocusedWindowAttribute as CFString, &focusedWindowValue)
        if let focusedWindowValue {
            let focusedWindow = UIElement(focusedWindowValue as! AXUIElement)
            if focusedWindow.children.count > 0 {
                self.mainWindow = focusedWindow
                return focusedWindow
            }
        }

        // Fallback to any window
        let window = appElement.findChild(role: "AXWindow")
        if let window, window.children.count > 0 {
            self.mainWindow = window
            return window
        }
        return nil
    }
    
    func focusedElement() -> UIElement? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(appElement.element, kAXFocusedUIElementAttribute as CFString, &value)
        guard let value else { return nil }
        return UIElement(value as! AXUIElement)
    }
    
    // Find ALL elements recursively (debug helper)
    func findAllElements() -> [(role: String, description: String?)] {
        guard let window = ensureWindow() else { return [] }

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

    func containsStaticText(_ needle: String) -> Bool {
        guard let window = ensureWindow() else { return false }
        let texts = window.findChildren(role: "AXStaticText")
        let q = needle.lowercased()
        return texts.contains { ($0.stringValue ?? "").lowercased().contains(q) }
    }
    
    // Find chat list (left panel) - look for buttons (chat items)
    func findChatList() -> UIElement? {
        guard let window = ensureWindow() else { return nil }
        
        // Chat list is typically buttons on the left side
        return window.findChild(role: "AXGroup")
    }
    
    // Find search field - look for text field in the chat list area
    func findSearchField() -> UIElement? {
        guard let window = ensureWindow() else { return nil }
        
        return window.findChild(role: "AXTextField")
    }
    
    // Find message input text area (right panel)
    // IMPORTANT: do NOT fallback to AXTextField (often search field)
    func findMessageInput() -> UIElement? {
        guard let window = ensureWindow() else { return nil }

        let areas = window.findChildren(role: "AXTextArea")
        if areas.isEmpty { return nil }

        // Prefer a focused text area first
        if let focused = focusedElement(), focused.role == "AXTextArea" {
            return focused
        }

        // Otherwise return the last textarea (usually composer at bottom)
        return areas.last
    }
    
    // Find send button - look for button near text input
    func findSendButton() -> UIElement? {
        guard let window = ensureWindow() else { return nil }
        
        let buttons = window.findChildren(role: "AXButton")
        for button in buttons {
            let desc = button.description?.lowercased() ?? ""
            let title = button.title?.lowercased() ?? ""
            if desc.contains("send") || title.contains("send") ||
               desc.contains("보내기") || desc.contains("attachment") {
                return button
            }
        }
        return buttons.first
    }
    
    // Find chat by name - search through buttons/list items
    func findChat(named name: String) -> UIElement? {
        guard let window = ensureWindow() else { return nil }
        
        let buttons = window.findChildren(role: "AXButton")
        for button in buttons {
            let title = button.title?.lowercased() ?? ""
            let desc = button.description?.lowercased() ?? ""
            if title.contains(name.lowercased()) || desc.contains(name.lowercased()) {
                return button
            }
        }
        
        let staticTexts = window.findChildren(role: "AXStaticText")
        for text in staticTexts {
            let value = text.stringValue?.lowercased() ?? ""
            if value.contains(name.lowercased()) && value.count < 50 {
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