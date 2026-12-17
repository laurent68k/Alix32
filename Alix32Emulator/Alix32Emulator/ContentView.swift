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

                Picker("Firmware", selection: Binding<Firmware>(
                    get: { controller.selectedFirmware },
                    set: { controller.selectedFirmware = $0 }
                )) {
                    ForEach(Firmware.allCases) { firmware in
                        Text(firmware.rawValue).tag(firmware)
                    }
                }
                .pickerStyle(.menu)

                Button("Registers") {
                    openWindow(id: "registers")
                }
                
                Button("Memory") {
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
                Color(.black)

                AlixTerminalView(controller: controller)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 800, minHeight: 500)
    }
}

/*#Preview {
    ContentView()
}*/
