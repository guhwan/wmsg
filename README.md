# wmsg - WhatsApp CLI for macOS

A command-line tool to send WhatsApp messages on macOS using Accessibility APIs.

## Overview

wmsg uses macOS Accessibility APIs to control WhatsApp, similar to how [kmsg](https://github.com/channprj/kmsg) works for KakaoTalk. It opens a new chat via keyboard shortcuts, types the recipient name, and sends the message.

## Requirements

- macOS 13.0+
- WhatsApp for macOS installed
- **Accessibility permission** granted (System Settings → Privacy & Security → Accessibility)

## Installation

```bash
# Clone or download the project
cd /Users/gmac/Projects/wmsg

# Build
swift build

# Or install globally (optional)
# swift build -c release
# cp .build/release/wmsg /usr/local/bin/
```

## Usage

### Send a Message

```bash
swift run wmsg send "Contact Name" "Your message here"
```

**Example:**
```bash
swift run wmsg send "Mom" "Hello from CLI!"
swift run wmsg send "나" "테스트 메시지"
```

**If actions are too fast, increase delay:**
```bash
swift run wmsg send "Mom" "Hello" --delay 2
```

**Debug mode (type message but do NOT press Enter):**
```bash
swift run wmsg send "Mom" "Hello" --debug-mode
```

### Check Status

```bash
swift run wmsg status
```

Output:
```
🔍 Checking WhatsApp status...

✅ Accessibility: Granted
✅ WhatsApp: Running (PID: 12345)
✅ Window: Available
✅ Message input: Found
```

### List Recent Chats

```bash
swift run wmsg chats
```

### Inspect UI Elements (Debugging)

```bash
# Show all UI elements (depth 3)
swift run wmsg inspect

# Filter by role
swift run wmsg inspect -r AXTextArea
swift run wmsg inspect -r AXButton
```

### Help

```bash
swift run wmsg --help
swift run wmsg send --help
```

## How It Works

1. **Activate WhatsApp** - Brings WhatsApp to foreground
2. **Open New Chat** - Sends `Cmd+N` keyboard shortcut
3. **Search Contact** - Types the recipient name
4. **Select Chat** - Presses `↓` arrow then `Enter` to select first result
5. **Type Message** - Types the message text
6. **Send** - Presses `Enter` to send

## Project Structure

```
wmsg/
├── Package.swift           # Swift Package manifest
├── Sources/
│   └── wmsg/
│       ├── wmsg.swift           # Main entry point
│       ├── Accessibility/
│       │   ├── UIElement.swift      # AX UI element wrapper
│       │   └── AXActionRunner.swift # Keyboard/mouse actions
│       ├── WhatsApp/
│       │   └── WhatsAppApp.swift    # WhatsApp app interaction
│       └── Commands/
│           ├── StatusCommand.swift   # Status check
│           ├── InspectCommand.swift  # UI inspection
│           ├── ChatsCommand.swift    # List chats
│           ├── SendCommand.swift     # Send message
│           └── ReadCommand.swift     # Read messages
```

## Keyboard Shortcuts Used

| Key | Action |
|-----|--------|
| `Cmd+N` | New chat |
| `↓` (Down) | Select first search result |
| `Enter` | Open chat / Send message |

## Troubleshooting

### "Accessibility: NOT GRANTED"

Grant permission:
```bash
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
```

Enable `wmsg` or your terminal app.

### "WhatsApp: Not running"

Start WhatsApp first:
```bash
open -a WhatsApp
```

### Message not sent

- Make sure the contact name is correct
- Check that WhatsApp window is visible
- Try with a shorter contact name

## Similar Projects

- [kmsg](https://github.com/channprj/kmsg) - KakaoTalk CLI for macOS
- [whatsapp-send](https://github.com/openclaw/skills/tree/main/whatsapp-send) - URL scheme based WhatsApp sender

## License

MIT License