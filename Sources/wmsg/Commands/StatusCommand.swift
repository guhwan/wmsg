import Foundation
import AppKit
import ArgumentParser

struct StatusCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "Check if WhatsApp is running and accessibility is granted"
    )
    
    func run() throws {
        print("🔍 Checking WhatsApp status...\n")
        
        // Check accessibility
        let axGranted = AccessibilityPermission.ensureGranted()
        if axGranted {
            print("✅ Accessibility: Granted")
        } else {
            print("❌ Accessibility: NOT GRANTED")
            AccessibilityPermission.printInstructions()
        }
        
        // Check WhatsApp using bundle identifier
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "net.whatsapp.WhatsApp")
        let whatsapp = runningApps.first
        
        if let wa = whatsapp {
            print("✅ WhatsApp: Running (PID: \(wa.processIdentifier))")
        } else {
            print("❌ WhatsApp: Not running")
            print("   Please start WhatsApp first.")
        }
        
        print("")
        
        // Quick UI inspection if both available
        if axGranted, whatsapp != nil {
            do {
                let app = try WhatsAppApp()
                if let window = app.ensureWindow() {
                    print("✅ Window: Available (\(window.children.count) child elements)")
                    
                    // Quick check for key elements
                    if app.findMessageInput() != nil {
                        print("✅ Message input: Found")
                    }
                    if app.findSearchField() != nil {
                        print("✅ Search field: Found")
                    }
                }
            } catch {
                print("⚠️  Window check failed: \(error)")
            }
        }
    }
}