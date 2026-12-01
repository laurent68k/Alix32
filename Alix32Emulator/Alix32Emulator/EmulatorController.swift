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
    
    private let FIRMWARE_NAME = "Alix32-Mon"
    weak var terminalView: TerminalView?
    private let usim = USIMBridge()
    private var runTimer: Timer?
    
    override init() {
        super.init()
        usim.delegate = self
        
        self.loadROM()
        usim.reset()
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
            self?.usim.stepInstructions(5000)
        }
    }
    
    func pause() {
        runTimer?.invalidate()
        runTimer = nil
    }
    
    func reset() {
        runTimer?.invalidate()
        runTimer = nil
        
        usim.reset()
        
        terminalView?.feed(text: "\u{1B}[2J\u{1B}[H")
    }
    
    func sendOutput(_ text: String) {
        terminalView?.feed(text: text)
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
