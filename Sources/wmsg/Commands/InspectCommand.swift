import Foundation
import ArgumentParser

struct InspectCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "inspect",
        abstract: "Inspect WhatsApp UI elements for debugging"
    )
    
    @Option(name: .short, help: "Maximum depth to traverse")
    var depth: Int = 3
    
    @Option(name: .short, help: "Filter by role (e.g., AXTextField, AXButton)")
    var role: String?
    
    func run() throws {
        // Check accessibility first
        guard AccessibilityPermission.ensureGranted() else {
            AccessibilityPermission.printInstructions()
            return
        }
        
        print("📱 Inspecting WhatsApp UI...\n")
        
        let app = try WhatsAppApp()
        
        guard let window = app.ensureWindow() else {
            print("❌ Could not find WhatsApp window")
            return
        }
        
        if let roleFilter = role {
            print("🔍 Filtering by role: \(roleFilter)\n")
            printUIByRole(window, role: roleFilter, depth: depth)
        } else {
            printUI(window, depth: depth)
        }
    }
    
    func printUI(_ element: UIElement, depth: Int, indent: Int = 0) {
        guard depth >= 0 else { return }
        
        let prefix = String(repeating: "  ", count: indent)
        let role = element.role ?? "unknown"
        let desc = element.description ?? ""
        let value = element.stringValue ?? ""
        let title = element.title ?? ""
        
        var info = "\(prefix)[\(role)]"
        if !desc.isEmpty { info += " desc=\(desc)" }
        if !title.isEmpty { info += " title=\(title)" }
        if !value.isEmpty { 
            let truncated = value.count > 30 ? String(value.prefix(30)) + "..." : value
            info += " value=\(truncated)"
        }
        
        print(info)
        
        for child in element.children {
            printUI(child, depth: depth - 1, indent: indent + 1)
        }
    }
    
    func printUIByRole(_ element: UIElement, role: String, depth: Int, indent: Int = 0) {
        guard depth >= 0 else { return }
        
        if element.role == role {
            let desc = element.description ?? ""
            let value = element.stringValue ?? ""
            let title = element.title ?? ""
            
            var info = String(repeating: "  ", count: indent) + "[\(role)]"
            if !desc.isEmpty { info += " desc=\(desc)" }
            if !title.isEmpty { info += " title=\(title)" }
            if !value.isEmpty { 
                let truncated = value.count > 30 ? String(value.prefix(30)) + "..." : value
                info += " value=\(truncated)"
            }
            
            print(info)
        }
        
        for child in element.children {
            printUIByRole(child, role: role, depth: depth - 1, indent: indent + 1)
        }
    }
}