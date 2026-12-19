//
//  ContentView.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import SwiftTerm

struct ContentView: View {

    @Bindable var controller: EmulatorController
    @State private var selectedTheme: TerminalTheme = .dec
    @Environment(\.openWindow) private var openWindow
    
    var body: some View {

        VStack(spacing: 0) {

            HStack {

                Spacer()

                Picker("Hardware", selection: Binding<String>(
                    get: { controller.selectedHardware?.name ?? "" },
                    set: { controller.selectHardware(named: $0) }
                )) {
                    ForEach(controller.hardwareConfigurations) { hardware in
                        Text(hardware.name).tag(hardware.name)
                    }
                }
                .pickerStyle(.menu)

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

                Button("MC6821") {
                    openWindow(id: "mc6821")
                }
                .disabled(controller.mc6821States.isEmpty)
                
                Divider().frame(height: 16)

                Button("Reset") { controller.reset() }
                Button("Run") { controller.run() }
                Button("Pause") { controller.pause() }
            }
            .padding()

            HStack(spacing: 16) {
                Toggle("Timer (60 Hz)", isOn: $controller.timerEnabled)
                    .toggleStyle(.switch)

                Picker("Interrupt", selection: $controller.timerInterruptSelection) {
                    ForEach(TimerInterruptSelection.allCases) { source in
                        Text(source.title).tag(source)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)

                Spacer()
            }
            .padding(.horizontal)
            .padding(.bottom, 8)

            Divider()

            ZStack {
                Color(nsColor: selectedTheme.windowBackgroundColor)

                ZStack(alignment: .topLeading) {
                    Image("AlixMonitorFrame")
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 730, height: 520)

                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(nsColor: selectedTheme.backgroundColor))
                        .frame(width: 638, height: 385)
                        .offset(x: 46, y: 39)

                    AlixTerminalView(controller: controller, theme: selectedTheme)
                        .fixedSize()
                        .scaleEffect(0.97)
                        .offset(x: 45, y: 40)
                }
                .frame(width: 730, height: 520)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 950, minHeight: 600)
        .foregroundStyle(.white)
        .tint(.green)
        .preferredColorScheme(.dark)
        .background(
            Color(nsColor: selectedTheme.windowBackgroundColor)
                .ignoresSafeArea()
        )
        .alert(
            "Erreur de configuration matérielle",
            isPresented: Binding(
                get: { controller.hardwareError != nil },
                set: { if !$0 { controller.hardwareError = nil } }
            )
        ) {
            Button("OK") { controller.hardwareError = nil }
        } message: {
            Text(controller.hardwareError ?? "")
        }
    }
}

/*#Preview {
    ContentView()
}*/
