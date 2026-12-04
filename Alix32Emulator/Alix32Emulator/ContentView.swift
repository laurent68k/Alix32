//
//  ContentView.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import SwiftTerm

struct ContentView: View {

    var controller = EmulatorController()
    @Environment(\.openWindow) private var openWindow
    
    var body: some View {

        VStack(spacing: 0) {

            HStack {
                Text("Alix-32 Emulator")
                    .font(.headline)

                Spacer()

                Button("Registres") {
                    openWindow(id: "registers")
                }
                
                Button("Mémoire") {
                    openWindow(id: "memory")
                }
                
                Divider().frame(height: 16)

                Button("Reset") { controller.reset() }
                Button("Run") { controller.run() }
                Button("Pause") { controller.pause() }
            }
            .padding()

            Divider()

            ZStack {
                Color( .black
//                    red: 0.02,
//                    green: 0.06,
//                    blue: 0.02
                )

                AlixTerminalView(controller: controller)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
//            AlixTerminalView(controller: controller)
//                .frame(maxWidth: .infinity,
//                       maxHeight: .infinity)
        }
        .frame(minWidth: 800, minHeight: 500)
    }
}

/*#Preview {
    ContentView()
}*/
