import Foundation
import ApplicationServices

// MARK: - Accessibility Permission
struct AccessibilityPermission {
    static func ensureGranted() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
    
    static func printInstructions() {
        print("Accessibility permission is required.")
        print("Please grant permission in:")
        print("  System Settings > Privacy & Security > Accessibility")
        print("  Enable 'wmsg' or the terminal app you're running from.")
    }
}

// MARK: - UIElement Extension
class UIElement {
    let element: AXUIElement
    
    init(_ element: AXUIElement) {
        self.element = element
    }
    
    convenience init(application: String) {
        let app = AXUIElementCreateApplication(getpid())
        var pid: pid_t = 0
        let appList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for window in appList {
            if let ownerName = window[kCGWindowOwnerName as String] as? String,
               ownerName == application {
                pid = window[kCGWindowOwnerPID as String] as? pid_t ?? 0
                break
            }
        }
        self.init(AXUIElementCreateApplication(pid))
    }
    
    var isFocused: Bool {
        var focused: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXFocusedAttribute as CFString, &focused)
        return (focused as? Bool) ?? false
    }
    
    var stringValue: String? {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value)
        return value as? String
    }
    
    var description: String? {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXDescriptionAttribute as CFString, &value)
        return value as? String
    }
    
    var role: String? {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value)
        return value as? String
    }
    
    var title: String? {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &value)
        return value as? String
    }
    
    var children: [UIElement] {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard let arr = value as? [AXUIElement] else { return [] }
        return arr.map { UIElement($0) }
    }
    
    func focus() throws {
        let result = AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, true as CFTypeRef)
        if result != .success {
            throw NSError(domain: "AX", code: Int(result.rawValue), userInfo: nil)
        }
    }
    
    func setAttribute(_ attribute: String, value: CFTypeRef) throws {
        let result = AXUIElementSetAttributeValue(element, attribute as CFString, value)
        if result != .success {
            throw NSError(domain: "AX", code: Int(result.rawValue), userInfo: nil)
        }
    }
    
    func press() throws {
        let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
        if result != .success {
            throw NSError(domain: "AX", code: Int(result.rawValue), userInfo: nil)
        }
    }
    
    // Find child by role
    func findChild(role: String) -> UIElement? {
        for child in children {
            if child.role == role {
                return child
            }
            if let found = child.findChild(role: role) {
                return found
            }
        }
        return nil
    }
    
    // Find children by role
    func findChildren(role: String) -> [UIElement] {
        var results: [UIElement] = []
        for child in children {
            if child.role == role {
                results.append(child)
            }
            results.append(contentsOf: child.findChildren(role: role))
        }
        return results
    }
    
    // Find by description
    func findChild(description: String) -> UIElement? {
        for child in children {
            if child.description == description {
                return child
            }
            if let found = child.findChild(description: description) {
                return found
            }
        }
        return nil
    }
    
    // Find by title
    func findChild(title: String) -> UIElement? {
        for child in children {
            if child.title == title {
                return child
            }
            if let found = child.findChild(title: title) {
                return found
            }
        }
        return nil
    }
}