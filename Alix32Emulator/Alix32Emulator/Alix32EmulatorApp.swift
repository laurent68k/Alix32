//
//  Alix32EmulatorApp.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import AppKit

@main
struct Alix32EmulatorApp: App {
    @NSApplicationDelegateAdaptor(Alix32AppDelegate.self) private var appDelegate
    @State private var controller = EmulatorController()
    @State private var selectedTheme: TerminalTheme = .dec
    
    var body: some Scene {
        WindowGroup {
            ContentView(controller: controller, selectedTheme: $selectedTheme)
        }
        .commands {            
            BoardsCommands(controller: controller)
            FirmwareCommands(controller: controller)
            CPUCommands()
            ComponentsCommands(controller: controller)
            ThemeCommands(selectedTheme: $selectedTheme)
        }
        
        // Optional secondary window (MC6809 registers)
        Window("MC6809 Registers", id: "registers") {
            RegistersView(controller: controller)
        }
        .windowResizability(.contentSize)

        Window("Disassemble", id: "disassemble") {
            DisassemblyView(controller: controller)
        }
        .windowResizability(.contentSize)
        
        WindowGroup("Memory", id: "memory", for: HardwareComponentWindowTarget.self) { target in
            if let target = target.wrappedValue {
                MemoryView(controller: controller, target: target)
            }
        }
        .windowResizability(.contentSize)

        WindowGroup("MC6821 PIA", id: "mc6821", for: HardwareComponentWindowTarget.self) { target in
            MC6821View(controller: controller, target: target.wrappedValue)
        }
        .windowResizability(.contentSize)

        WindowGroup("MC6850 Spy", id: "mc6850", for: HardwareComponentWindowTarget.self) { target in
            if let target = target.wrappedValue,
               let address = UInt16(exactly: target.address),
               let model = controller.serialSpyModels[address] {
                SerialSpyWindow(spyModel: model, deviceName: target.name, address: address)
            }
        }
    }
}

private final class Alix32AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let mainMenu = NSApp.mainMenu else { return }
        for title in ["File", "Edit"] {
            if let item = mainMenu.items.first(where: { $0.title == title }) {
                mainMenu.removeItem(item)
            }
        }
    }
}

private struct ThemeCommands: Commands {
    @Binding var selectedTheme: TerminalTheme

    var body: some Commands {
        CommandMenu("Theme") {
            ForEach(TerminalTheme.allCases) { theme in
                Toggle(
                    theme.title,
                    isOn: Binding(
                        get: { selectedTheme == theme },
                        set: { if $0 { selectedTheme = theme } }
                    )
                )
            }
        }
    }
}

private struct CPUCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("CPU") {
            Button("Registers") {
                openWindow(id: "registers")
            }
            Button("Disassemble") {
                openWindow(id: "disassemble")
            }
        }
    }
}

private struct BoardsCommands: Commands {
    @Bindable var controller: EmulatorController

    var body: some Commands {
        CommandMenu("Boards") {
            ForEach(controller.hardwareConfigurations) { hardware in
                Toggle(
                    hardware.name,
                    isOn: Binding(
                        get: { controller.selectedHardware?.id == hardware.id },
                        set: { isSelected in
                            if isSelected {
                                controller.selectHardware(named: hardware.name)
                            }
                        }
                    )
                )
            }
        }
    }
}

private struct FirmwareCommands: Commands {
    @Bindable var controller: EmulatorController

    var body: some Commands {
        CommandMenu("Firmware") {
            ForEach(Firmware.allCases) { firmware in
                Toggle(
                    firmware.rawValue,
                    isOn: Binding(
                        get: { controller.selectedFirmware == firmware },
                        set: { isSelected in
                            if isSelected {
                                controller.selectedFirmware = firmware
                            }
                        }
                    )
                )
            }
        }
    }
}

private struct ComponentsCommands: Commands {
    @Bindable var controller: EmulatorController
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Components") {
            if let hardware = controller.selectedHardware {
                ForEach(hardware.devices.indices, id: \.self) { index in
                    let device = hardware.devices[index]
                    if let address = device.addressValue, address <= 0xFFFF {
                        let target = HardwareComponentWindowTarget(
                            name: device.name,
                            address: UInt16(address)
                        )
                        Button("\(device.name) — At $\(String(format: "%04X", address))") {
                            switch device.type {
                            case .ram, .rom:
                                openWindow(id: "memory", value: target)
                            case .mc6821:
                                openWindow(id: "mc6821", value: target)
                            case .mc6850:
                                openWindow(id: "mc6850", value: target)
                            case .unknown:
                                break
                            }
                        }
                        .disabled(device.isUnknown)
                    }
                }
            }
        }
    }
}
