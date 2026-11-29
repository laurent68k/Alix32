//
//  ContentViewController.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import SwiftTerm

@Observable
class EmulatorController {
    weak var terminalView: TerminalView?
    
    enum BinaryFileError: Error {
        case invalidExtension
        case fileNotFound
    }
    
    func sendOutput(_ text: String) {
        terminalView?.feed(text: text)
    }
        
    func reset() {
        // Efface l'écran et replace le curseur en haut à gauche (séquence ANSI)
        terminalView?.feed(text: "\u{1B}[2J\u{1B}[H")
        sendOutput("Alix-32 Reset...\r\n")
    }
    
    func run() {
        
        if let fileURL = Bundle.main.url(forResource: "Alix-Mon", withExtension: "bin") {
            do {
                let bytes = try loadBinaryFile(at: fileURL)
                print("Fichier chargé : \(bytes.count) octets")
                // Exemple : lire le premier octet en hexadécimal
                if let firstByte = bytes.first {
                    print(String(format: "Premier octet : 0x%02X", firstByte))
                }
            } catch {
                print("Erreur lors du chargement : \(error)")
            }
        }
        
        sendOutput("Running...\r\n")
    }
    
    func pause() {
        sendOutput("Paused.\r\n")
    }
    
    func receiveInput(_ bytes: [UInt8]) {
        // Exemple temporaire : écho local dans le terminal pour tester le clavier
        for byte in bytes {
            if byte == 13 { // Touche Entrée (CR)
                sendOutput("\r\n")
            } else {
                terminalView?.feed(byteArray: [byte])
            }
        }
    }
    
    func loadBinaryFile(at url: URL) throws -> [UInt8] {
        // 1. Vérifier que l'extension est bien .bin ou .rom (insensible à la casse)
        let fileExtension = url.pathExtension.lowercased()
        guard fileExtension == "bin" || fileExtension == "rom" else {
            throw BinaryFileError.invalidExtension
        }
        
        // 2. Vérifier que le fichier existe sur le disque
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw BinaryFileError.fileNotFound
        }
        
        // 3. Charger les données brutes et les convertir en [UInt8]
        let data = try Data(contentsOf: url)
        return Array(data)
    }
    
}

