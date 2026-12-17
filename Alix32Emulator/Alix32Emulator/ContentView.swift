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
    @State private var selectedTheme: TerminalTheme = .dec
    @Environment(\.openWindow) private var openWindow
    
    var body: some View {

        VStack(spacing: 0) {

            HStack {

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

                Picker("Theme", selection: $selectedTheme) {
                    ForEach(TerminalTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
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
                Color(nsColor: selectedTheme.windowBackgroundColor)

                AlixTerminalView(controller: controller, theme: selectedTheme)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 800, minHeight: 500)
        .foregroundStyle(.white)
        .tint(.green)
        .preferredColorScheme(.dark)
        .background(
            Color(nsColor: selectedTheme.windowBackgroundColor)
                .ignoresSafeArea()
        )
    }
}

/*#Preview {
    ContentView()
}*/
