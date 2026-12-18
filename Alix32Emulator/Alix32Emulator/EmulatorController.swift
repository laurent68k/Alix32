//
//  ContentViewController.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import SwiftTerm

enum Firmware: String, CaseIterable, Identifiable {
    case alix32Mon = "Alix32Mon"
    case cocoBasic = "CocoBasic"
    case sbc6809GMon = "SBC6809GMon"

    var id: String { rawValue }
}

enum TimerInterruptSelection: String, CaseIterable, Identifiable {
    case nmi
    case irq
    case firq

    var id: String { rawValue }
    var title: String { rawValue.uppercased() }

    var bridgeValue: USIMTimerInterruptType {
        switch self {
        case .nmi: return .NMI
        case .irq: return .IRQ
        case .firq: return .FIRQ
        }
    }
}

@Observable
class EmulatorController: NSObject, USIMSerialDelegate {
    
    private(set) var hardwareConfigurations: [HardwareConfiguration] = []
    private(set) var selectedHardware: HardwareConfiguration?
    var hardwareError: String?

    var selectedFirmware: Firmware = .alix32Mon {
        didSet {
            if oldValue != selectedFirmware {
                loadFirmware()
            }
        }
    }
    
    weak var terminalView: TerminalView?
    private let usim = USIMBridge()
    private var runTimer: Timer?
    private var tickCounter = 0
    var timerEnabled = false {
        didSet {
            usim.setTimerEnabled(timerEnabled)
        }
    }
    var timerInterruptSelection: TimerInterruptSelection = .irq {
        didSet {
            usim.setTimerInterruptType(timerInterruptSelection.bridgeValue)
        }
    }
    var currentInstruction = DisassembledInstruction(address: 0, bytes: [], mnemonic: "---", operand: "")

    // Register state exposed to all SwiftUI windows
    var registers = MC6809Registers()
    
    override init() {
        super.init()
        usim.delegate = self

        do {
            hardwareConfigurations = try HardwareConfiguration.loadBundled()
            if let initialHardware = hardwareConfigurations.first {
                try applyHardware(initialHardware)
                selectedHardware = initialHardware
            }
        } catch {
            hardwareError = error.localizedDescription
        }

        if selectedHardware != nil {
            loadROM()
        }
        usim.reset()
        refreshRegisters()
    }

    func selectHardware(named name: String) {
        guard let hardware = hardwareConfigurations.first(where: { $0.name == name }) else {
            return
        }
        runTimer?.invalidate()
        runTimer = nil
        do {
            try applyHardware(hardware)
            selectedHardware = hardware
            hardwareError = nil
            loadROM()
            reset()
        } catch {
            hardwareError = error.localizedDescription
        }
    }

    private func applyHardware(_ hardware: HardwareConfiguration) throws {
        try usim.configureHardware(hardware.devices.map(\.bridgeValue))
        usim.setTimerEnabled(timerEnabled)
        usim.setTimerInterruptType(timerInterruptSelection.bridgeValue)
    }
    
    func refreshRegisters() {
        registers = usim.getRegisters()
        let data = usim.readBytes(atAddress: registers.pc, length: 5)
        currentInstruction = Disassembler6809.disassemble(at: registers.pc, bytes: [UInt8](data))
     }
    
    // Receives bytes transmitted by the 6809 and displays them in SwiftTerm
    func didTransmitByte(_ byte: UInt8) {
        DispatchQueue.main.async {
            self.terminalView?.feed(byteArray: [byte])
        }
    }
    
    // Sends keystrokes entered in SwiftTerm to the 6809
    func receiveInput(_ bytes: [UInt8]) {
        for byte in bytes {
            usim.receiveSerialByte(byte)
        }
    }
    
    func run() {
        // Throttled execution loop (e.g. 5000 instructions every 10 ms)
        runTimer?.invalidate()
        runTimer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.usim.stepInstructions(5000)
            
            self.tickCounter += 1
            if self.tickCounter % 5 == 0 {
                self.refreshRegisters()
            }
        }
    }
    
    func pause() {
        runTimer?.invalidate()
        runTimer = nil
        refreshRegisters()
    }
    
    func step() {
        // 1. Stop continuous execution if active (without clearing the screen)
        runTimer?.invalidate()
        runTimer = nil
        
        // 2. Execute exactly one 6809 instruction
        usim.stepInstructions(1)
        
        // 3. Update the registers and disassembly at PC
        refreshRegisters()
    }
    
    func reset() {
        runTimer?.invalidate()
        runTimer = nil
        
        usim.reset()
        refreshRegisters()
        
        terminalView?.feed(text: "\u{1B}[2J\u{1B}[H")
    }
    
    func sendOutput(_ text: String) {
        terminalView?.feed(text: text)
    }
    
    func readMemory(at address: UInt16, length: Int) -> [UInt8] {
        let data = usim.readBytes(atAddress: address, length: UInt(length))
        return [UInt8](data)
    }
    
    func writeMemory(byte: UInt8, at address: UInt16) {
        usim.writeByte(byte, atAddress: address)
        // Also refresh the disassembly if the user modified the instruction at PC
        refreshRegisters()
    }

    
    fileprivate func loadROM() {
        guard let rom = selectedHardware?.firmwareROM,
              let address = rom.addressValue,
              address <= 0xFFFF else {
            hardwareError = "La configuration matérielle sélectionnée ne fournit pas d’adresse de ROM valide."
            return
        }

        guard let size = rom.size,
              let fileURL = Bundle.main.url(forResource: selectedFirmware.rawValue, withExtension: "bin") else {
            hardwareError = "Le firmware ou la taille de ROM de la configuration est introuvable."
            return
        }
        do {
            let romData = try Data(contentsOf: fileURL)
            guard romData.count <= size else {
                hardwareError = "Le firmware dépasse la taille de ROM définie pour « \(selectedHardware?.name ?? "") »."
                return
            }
            usim.loadROM(romData, atAddress: UInt16(address))
        } catch {
            hardwareError = "Impossible de charger le firmware : \(error.localizedDescription)"
        }
    }

    private func loadFirmware() {
        runTimer?.invalidate()
        runTimer = nil
        loadROM()
        reset()
    }
}
