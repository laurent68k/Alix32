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
    
    private let FIRMWARE_NAME = "Alix32Mon"
    //private let FIRMWARE_NAME = "CocoBasic"
    
    weak var terminalView: TerminalView?
    private let usim = USIMBridge()
    private var runTimer: Timer?
    private var tickCounter = 0
    var currentInstruction = DisassembledInstruction(address: 0, bytes: [], mnemonic: "---", operand: "")

    // État des registres exposé à toutes les fenêtres SwiftUI
    var registers = MC6809Registers()
    
    override init() {
        super.init()
        usim.delegate = self
        
        self.loadROM()
        usim.reset()
        self.refreshRegisters()
    }
    
    func refreshRegisters() {
        registers = usim.getRegisters()
        let data = usim.readBytes(atAddress: registers.pc, length: 5)
        currentInstruction = Disassembler6809.disassemble(at: registers.pc, bytes: [UInt8](data))
     }
    
    // Reçoit les octets émis par le 6809 et les affiche dans SwiftTerm
    func didTransmitByte(_ byte: UInt8) {
        DispatchQueue.main.async {
            self.terminalView?.feed(byteArray: [byte])
        }
    }
    
    // Envoie les touches tapées dans SwiftTerm vers le 6809
    func receiveInput(_ bytes: [UInt8]) {
        for byte in bytes {
            usim.receiveSerialByte(byte)
        }
    }
    
    func run() {
        // Boucle d'exécution cadencée (ex: 5000 instructions toutes les 10 ms)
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
        // 1. Arrête l'exécution continue si elle est active (sans effacer l'écran)
        runTimer?.invalidate()
        runTimer = nil
        
        // 2. Exécute exactement 1 instruction du 6809
        usim.stepInstructions(1)
        
        // 3. Met à jour les registres et le désassemblage de PC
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
        // Rafraîchit aussi le désassemblage si l'utilisateur a modifié l'instruction pointée par PC
        refreshRegisters()
    }

    
    fileprivate func loadROM() {
        guard let fileURL = Bundle.main.url(forResource: FIRMWARE_NAME, withExtension: "bin"),
              let romData = try? Data(contentsOf: fileURL) else {
            sendOutput("Error : Unable to load the embedded firmware.\r\n")
            return
        }
        
        // Charge la ROM en haut de mémoire (exemple : 0xE000 pour une ROM de 8 Ko)
        let loadAddress = UInt16(0x10000 - romData.count)
        usim.loadROM(romData, atAddress: loadAddress)
    }
}
