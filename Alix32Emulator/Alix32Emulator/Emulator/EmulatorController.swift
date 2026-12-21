//
//  ContentViewController.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import SwiftTerm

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
    var mc6821States: [MC6821State] = []
    private(set) var serialSpyModels: [UInt16: SerialSpyModel] = [:]
    private(set) var terminalSerialAddress: UInt16?
    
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
        try usim.configureHardware(hardware.devices.compactMap(\.bridgeValue))
        serialSpyModels = Dictionary(
            uniqueKeysWithValues: hardware.devices.compactMap { device in
                guard device.type == .mc6850,
                      let address = device.addressValue,
                      address <= 0xFFFF else {
                    return nil
                }
                return (UInt16(address), SerialSpyModel())
            }
        )
        if let terminalDevice = hardware.terminalDevice,
           let address = terminalDevice.addressValue {
            terminalSerialAddress = UInt16(exactly: address)
        } else {
            terminalSerialAddress = nil
        }
        usim.setTimerEnabled(timerEnabled)
        usim.setTimerInterruptType(timerInterruptSelection.bridgeValue)
    }
    
    func refreshRegisters() {
        registers = usim.getRegisters()
        let data = usim.readBytes(atAddress: registers.pc, length: 5)
        currentInstruction = Disassembler6809.disassemble(at: registers.pc, bytes: [UInt8](data))
        refreshMC6821States()
     }

    private func refreshMC6821States() {
        mc6821States = usim.getMC6821States().map { state in
            MC6821State(
                address: state.address,
                portADirection: state.portADirection,
                portAInput: state.portAInput,
                portAOutput: state.portAOutput,
                portBDirection: state.portBDirection,
                portBInput: state.portBInput,
                portBOutput: state.portBOutput
            )
        }
    }

    func setMC6821Pin(address: UInt16, port: MC6821Port, bit: Int, high: Bool) {
        guard (0..<8).contains(bit) else { return }
        guard let index = mc6821States.firstIndex(where: { $0.address == address }) else {
            return
        }

        var state = mc6821States[index]
        let mask = UInt8(1 << bit)
        switch port {
        case .a:
            guard state.portADirection & mask == 0 else { return }
            if high {
                state.portAInput |= mask
            } else {
                state.portAInput &= ~mask
            }
        case .b:
            guard state.portBDirection & mask == 0 else { return }
            if high {
                state.portBInput |= mask
            } else {
                state.portBInput &= ~mask
            }
        }

        guard usim.setMC6821Inputs(
            atAddress: address,
            portA: state.portAInput,
            portB: state.portBInput
        ) else {
            hardwareError = String(format: "The MC6821 at address $%04X is no longer configured.", address)
            return
        }
        refreshMC6821States()
    }

    // Receives bytes transmitted by the 6809 and displays them in SwiftTerm
    func didTransmitByte(_ byte: UInt8, fromAddress address: UInt16) {
        DispatchQueue.main.async {
            self.serialSpyModels[address]?.appendSent(byte)
            if self.terminalSerialAddress == address {
                self.terminalView?.feed(byteArray: [byte])
            }
        }
    }
    
    // Sends keystrokes entered in SwiftTerm to the 6809
    func receiveInput(_ bytes: [UInt8]) {
        guard let address = terminalSerialAddress else { return }
        for byte in bytes {
            serialSpyModels[address]?.appendReceived(byte)
            usim.receiveSerialByte(byte, atAddress: address)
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
        run()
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
        guard let roms = selectedHardware?.firmwareROMs, !roms.isEmpty else {
            hardwareError = "The selected hardware configuration does not provide a valid ROM address."
            return
        }

        guard let fileURL = Bundle.main.url(forResource: selectedFirmware.rawValue, withExtension: "bin") else {
            hardwareError = "The firmware file for this configuration could not be found."
            return
        }

        do {
            let romData = try Data(contentsOf: fileURL)

            var targetAddresses: [UInt16] = []
            for rom in roms {
                guard let address = rom.addressValue,
                      address <= 0xFFFF,
                      let size = rom.size else {
                    hardwareError = "The bootloader ROM “\(rom.name)” has an invalid address or size."
                    return
                }
                guard romData.count <= size else {
                    hardwareError = "The firmware exceeds the size of the “\(rom.name)” ROM."
                    return
                }
                targetAddresses.append(UInt16(address))
            }

            for address in targetAddresses {
                usim.loadROM(romData, atAddress: address)
            }
        } catch {
            hardwareError = "Unable to load firmware: \(error.localizedDescription)"
        }
    }

    private func loadFirmware() {
        runTimer?.invalidate()
        runTimer = nil
        loadROM()
        reset()
    }
}
