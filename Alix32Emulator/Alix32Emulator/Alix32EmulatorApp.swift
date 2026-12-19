//
//  Alix32EmulatorApp.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI

@main
struct Alix32EmulatorApp: App {
    @State private var controller = EmulatorController()
    
    var body: some Scene {
        WindowGroup {
            ContentView(controller: controller)
        }
        
        // Optional secondary window (MC6809 registers)
        Window("MC6809 Registers", id: "registers") {
            RegistersView(controller: controller)
        }
        .windowResizability(.contentSize)
        
        // Memory inspector window
        Window("Alix-32 Memory", id: "memory") {
            MemoryView(controller: controller)
        }
        .windowResizability(.contentSize)

        Window("MC6821 PIA", id: "mc6821") {
            MC6821View(controller: controller)
        }
        .windowResizability(.contentSize)
    }
}
