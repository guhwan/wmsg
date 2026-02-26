import ArgumentParser
import Foundation

@main
struct Wmsg: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "wmsg",
        abstract: "A CLI tool for WhatsApp on macOS",
        discussion: """
            wmsg uses macOS Accessibility APIs to interact with WhatsApp.

            Before using wmsg, make sure:
            1. WhatsApp is installed and running
            2. Accessibility permission is granted (System Settings > Privacy & Security > Accessibility)

            Run 'wmsg status' to check if everything is set up correctly.
            """,
        version: "0.1.0",
        subcommands: [
            StatusCommand.self as any ParsableCommand.Type,
            InspectCommand.self as any ParsableCommand.Type,
            ChatsCommand.self as any ParsableCommand.Type,
            SendCommand.self as any ParsableCommand.Type,
            ReadCommand.self as any ParsableCommand.Type
        ],
        defaultSubcommand: StatusCommand.self as any ParsableCommand.Type
    )
}