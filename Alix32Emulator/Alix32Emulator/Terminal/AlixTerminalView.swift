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
        
        
        // Attacher le délégué pour capter le clavier et les événements du terminal
        terminal.terminalDelegate = context.coordinator
        
        // Police et couleurs style DEC VT100 (phosphore vert P31)
        terminal.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let decGreen = NSColor(red: 0.20, green: 1.0, blue: 0.20, alpha: 1.0)
        let decBackground = NSColor(red: 0.02, green: 0.06, blue: 0.02, alpha: 1.0)

        terminal.nativeForegroundColor = decGreen
        terminal.nativeBackgroundColor = decBackground
        terminal.caretColor = decGreen
        
        // Taille correspondant exactement à 80 x 24
        let optimalSize = terminal.getOptimalFrameSize()
        terminal.setFrameSize(optimalSize.size)
        
        controller.terminalView = terminal
        
        // Donner automatiquement le focus clavier au terminal au lancement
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
    }
    
    // MARK: - Coordinator (Pont entre SwiftTerm et EmulatorController)
    class Coordinator: NSObject, TerminalViewDelegate {
        var controller: EmulatorController
        
        init(controller: EmulatorController) {
            self.controller = controller
        }
        
        // Appelé à chaque frappe clavier dans le terminal
        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            // Transmet les octets saisis (ASCII / séquences d'échappement) au contrôleur
            controller.receiveInput(Array(data))
        }
        
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            // Utile si vous devez notifier l'émulateur d'un changement de taille (ex: 80x24)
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
