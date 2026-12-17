//
//  TerminalView.swift.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import AppKit
import SwiftTerm

struct AlixTerminalView: NSViewRepresentable {

    var controller: EmulatorController
    var theme: TerminalTheme
    
    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }
    
    func makeNSView(context: Context) -> TerminalView {
        
        let options = TerminalOptions(
                cols: 80,
                rows: 24,
                termName: "vt100"
            )
        
        let terminal = TerminalView(frame: .zero, font: nil, options: options)
        
        
        // Attach the delegate to capture keyboard input and terminal events
        terminal.terminalDelegate = context.coordinator
        
        terminal.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        apply(theme: theme, to: terminal)
        
        // Size the terminal to exactly 80 x 24
        let optimalSize = terminal.getOptimalFrameSize()
        terminal.setFrameSize(optimalSize.size)
        
        controller.terminalView = terminal
        
        // Automatically give the terminal keyboard focus on launch
        DispatchQueue.main.async {
            terminal.window?.makeFirstResponder(terminal)
        }
        
        return terminal
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: TerminalView,
        context: Context
    ) -> CGSize? {

        let optimalSize = nsView.getOptimalFrameSize()

        return optimalSize.size
    }
    
    func updateNSView(_ nsView: TerminalView, context: Context) {
        apply(theme: theme, to: nsView)
    }

    private func apply(theme: TerminalTheme, to terminal: TerminalView) {
        terminal.nativeForegroundColor = theme.foregroundColor
        terminal.nativeBackgroundColor = theme.backgroundColor
        terminal.caretColor = theme.caretColor
    }
    
    // MARK: - Coordinator (bridge between SwiftTerm and EmulatorController)
    class Coordinator: NSObject, TerminalViewDelegate {
        var controller: EmulatorController
        
        init(controller: EmulatorController) {
            self.controller = controller
        }
        
        // Called for each keystroke in the terminal
        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            // Forward typed bytes (ASCII / escape sequences) to the controller
            controller.receiveInput(Array(data))
        }
        
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            // Useful if the emulator needs to be notified of a size change (e.g. 80x24)
        }
        
        func setTerminalTitle(source: TerminalView, title: String) {}
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        func requestOpenLink(source: TerminalView, link: String, params: [String : String]) {}
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
        func clipboardCopy(source: TerminalView, content: Data) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(content, forType: .string)
        }
    }
}
