//
//  TerminalContainer.swift
//  VT100Terminal
//
//  Created by Laurent Favard on 13/12/2026.
//

import SwiftUI
import SwiftTerm

struct TerminalContainer: NSViewRepresentable {

    let controller: TerminalController
    let theme: TerminalTheme

    func makeNSView(context: Context) -> TerminalView {

        let options = TerminalOptions(
                cols: 80,
                rows: 24,
                termName: "vt100"
            )
        
        let terminal = TerminalView(frame: .zero, font: nil, options: options)

        // Use a DEC VT100-style font and apply the selected monochrome palette.
        terminal.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        apply(theme: theme, to: terminal)
        
        // Set the exact size for an 80 x 24 terminal.
        let optimalSize = terminal.getOptimalFrameSize()
        terminal.setFrameSize(optimalSize.size)

        terminal.terminalDelegate = controller

        controller.attach(to: terminal)

        // Give keyboard focus to the terminal.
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

    static func dismantleNSView(
        _ nsView: TerminalView,
        coordinator: ()
    ) {
        nsView.terminalDelegate = nil
    }
}
