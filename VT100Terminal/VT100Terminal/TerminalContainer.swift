//
//  TerminalContainer.swift
//  VT100Terminal
//
//  Created by Laurent Favard on 13/12/2026.
//

import SwiftUI
import SwiftTerm

enum TerminalTheme: String, CaseIterable, Identifiable {
    case amstradCPCGT65
    case atariSTTOS
    case atariXL
    case commodore64
    case dec
    case ibm3162Amber
    case pcXT
    case zxSpectrum

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dec: return "DEC"
        case .atariXL: return "Atari XL"
        case .pcXT: return "PC XT"
        case .zxSpectrum: return "ZX Spectrum"
        case .amstradCPCGT65: return "Amstrad CPC GT65"
        case .atariSTTOS: return "Atari ST/TOS"
        case .commodore64: return "Commodore 64"
        case .ibm3162Amber: return "IBM 3162 Amber"
        }
    }

    var foregroundColor: NSColor {
        switch self {
        case .dec:
            return NSColor(red: 0.20, green: 1.0, blue: 0.20, alpha: 1.0)
        case .atariXL, .pcXT, .zxSpectrum:
            return NSColor(white: 0.96, alpha: 1.0)
        case .amstradCPCGT65:
            return NSColor(red: 0.55, green: 1.0, blue: 0.40, alpha: 1.0)
        case .atariSTTOS:
            return NSColor(white: 0.05, alpha: 1.0)
        case .commodore64:
            return NSColor(red: 0.55, green: 0.78, blue: 1.0, alpha: 1.0)
        case .ibm3162Amber:
            return NSColor(red: 1.0, green: 0.68, blue: 0.0, alpha: 1.0)
        }
    }

    var backgroundColor: NSColor {
        switch self {
        case .dec:
            return NSColor(red: 0.02, green: 0.06, blue: 0.02, alpha: 1.0)
        case .atariXL:
            return NSColor(red: 0.04, green: 0.13, blue: 0.55, alpha: 1.0)
        case .pcXT, .zxSpectrum, .ibm3162Amber:
            return NSColor(white: 0.0, alpha: 1.0)
        case .amstradCPCGT65:
            return NSColor(red: 0.0, green: 0.025, blue: 0.0, alpha: 1.0)
        case .atariSTTOS:
            return NSColor(white: 0.92, alpha: 1.0)
        case .commodore64:
            return NSColor(red: 0.12, green: 0.20, blue: 0.55, alpha: 1.0)
        }
    }

    var windowBackgroundColor: NSColor {
        switch self {
        case .dec:
            return NSColor(red: 0.09, green: 0.11, blue: 0.09, alpha: 1.0)
        case .atariXL:
            return NSColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 1.0)
        case .pcXT:
            return NSColor(white: 0.15, alpha: 1.0)
        case .zxSpectrum:
            return NSColor(red: 0.08, green: 0.09, blue: 0.15, alpha: 1.0)
        case .amstradCPCGT65:
            return NSColor(red: 0.08, green: 0.11, blue: 0.08, alpha: 1.0)
        case .atariSTTOS:
            return NSColor(white: 0.22, alpha: 1.0)
        case .commodore64:
            return NSColor(red: 0.07, green: 0.09, blue: 0.16, alpha: 1.0)
        case .ibm3162Amber:
            return NSColor(red: 0.14, green: 0.10, blue: 0.06, alpha: 1.0)
        }
    }

    var caretColor: NSColor {
        switch self {
        case .zxSpectrum:
            return NSColor(red: 0.15, green: 0.35, blue: 1.0, alpha: 1.0)
        default:
            return foregroundColor
        }
    }
}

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
