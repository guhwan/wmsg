import Foundation
import ApplicationServices

// MARK: - AX Action Runner
struct AXActionRunner {
    private let traceEnabled: Bool
    
    init(traceEnabled: Bool = false) {
        self.traceEnabled = traceEnabled
    }
    
    func log(_ message: String) {
        guard traceEnabled else { return }
        print("[trace-ax] \(message)")
    }
    
    // Wait with timeout
    func waitUntil(label: String, timeout: TimeInterval, condition: () -> Bool) -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            if condition() {
                log("\(label): ready")
                return true
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return condition()
    }
    
    // Focus with verification
    @discardableResult
    func focusWithVerification(_ element: UIElement, label: String, attempts: Int = 3) -> Bool {
        for attempt in 1...max(attempts, 1) {
            do {
                try element.focus()
            } catch {
                log("\(label): focus attempt \(attempt) failed")
            }
            
            if element.isFocused || waitUntil(label: "\(label) focused", timeout: 0.25, condition: { element.isFocused }) {
                log("\(label): focused")
                return true
            }
            
            do {
                try element.press()
            } catch {
                log("\(label): press fallback failed")
            }
            
            if element.isFocused || waitUntil(label: "\(label) focused", timeout: 0.25, condition: { element.isFocused }) {
                return true
            }
            
            Thread.sleep(forTimeInterval: 0.08)
        }
        return false
    }
    
    // Set text with verification
    @discardableResult
    func setTextWithVerification(_ text: String, on element: UIElement, label: String, attempts: Int = 2) -> Bool {
        for attempt in 1...max(attempts, 1) {
            do {
                try element.setAttribute(kAXValueAttribute as String, value: text as CFString)
            } catch {
                log("\(label): set value attempt \(attempt) failed")
                Thread.sleep(forTimeInterval: 0.08)
                continue
            }
            
            let reflected = waitUntil(label: "\(label) value reflected", timeout: 0.3, condition: {
                element.stringValue == text
            })
            if reflected {
                return true
            }
            
            Thread.sleep(forTimeInterval: 0.08)
        }
        return false
    }
    
    // Type text character by character (fallback)
    func typeText(_ text: String) {
        for char in text {
            let source = CGEventSource(stateID: .hidSystemState)
            let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            
            if let unicode = char.unicodeScalars.first?.value {
                down?.keyboardSetUnicodeString(stringLength: 1, unicodeString: [UniChar(unicode)])
                up?.keyboardSetUnicodeString(stringLength: 1, unicodeString: [UniChar(unicode)])
            }
            
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
            Thread.sleep(forTimeInterval: 0.01)
        }
    }
    
    // Press Enter key
    func pressEnter() {
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: 36, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: 36, keyDown: false)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
    
    // Press Enter with verification
    @discardableResult
    func pressEnterWithVerification(on element: UIElement?, label: String, attempts: Int = 2) -> Bool {
        for attempt in 1...max(attempts, 1) {
            pressEnter()
            
            guard let element else {
                log("\(label): Enter sent")
                return true
            }
            
            // Wait for message to be sent (input should clear or change)
            if waitUntil(label: "\(label) message sent", timeout: 0.5, condition: {
                // Message sent typically means input is cleared or changed
                let current = element.stringValue ?? ""
                return current.isEmpty || current != element.stringValue
            }) {
                return true
            }
            
            Thread.sleep(forTimeInterval: 0.12)
        }
        return false
    }
}