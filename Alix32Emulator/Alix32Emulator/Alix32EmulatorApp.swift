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
        
        // Fenêtre secondaire optionnelle (Registres MC6809)
        Window("Registres MC6809", id: "registers") {
            RegistersView(controller: controller)
        }
        .windowResizability(.contentSize)
        
        // Nouvelle fenêtre Inspecteur Mémoire
        Window("Mémoire Alix-32", id: "memory") {
            MemoryView(controller: controller)
        }
        .windowResizability(.contentSize)
    }
}
