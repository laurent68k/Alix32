//
//  RegistersView.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 01/12/2026.
//

import Foundation
import SwiftUI

struct RegistersView: View {
    var controller: EmulatorController
    
    // Calcul de D (concaténation 16 bits de A et B)
    private var regD: UInt16 {
        (UInt16(controller.registers.a) << 8) | UInt16(controller.registers.b)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Barre d'outils rapide de débogage
            HStack {
                Button("Step (1 instr)") { controller.step() }
                Button("Pause") { controller.pause() }
                Spacer()
                Button("Refresh") { controller.refreshRegisters() }
            }
            
            Divider()
            
            // Encart d'instruction courante pointée par PC
            VStack(alignment: .leading, spacing: 4) {
                Text("Instruction courante (PC)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                HStack {
                    Text(String(format: "$%04X:", controller.currentInstruction.address))
                        .font(.system(.callout, design: .monospaced).bold())
                        .foregroundStyle(.green)
                    
                    Text(controller.currentInstruction.hexBytes)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                    
                    Spacer()
                    
                    Text(controller.currentInstruction.fullText)
                        .font(.system(.callout, design: .monospaced).bold())
                }
                .padding(8)
                .background(Color.secondary.opacity(0.12))
                .cornerRadius(6)
            }

            Divider()
            
            // Registres 16 bits
            Text("Registres 16 bits")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                GridRow {
                    RegisterCell(name: "PC", value: controller.registers.pc, digits: 4)
                    RegisterCell(name: "D",  value: regD, digits: 4)
                }
                GridRow {
                    RegisterCell(name: "X",  value: controller.registers.x, digits: 4)
                    RegisterCell(name: "Y",  value: controller.registers.y, digits: 4)
                }
                GridRow {
                    RegisterCell(name: "U",  value: controller.registers.u, digits: 4)
                    RegisterCell(name: "S",  value: controller.registers.s, digits: 4)
                }
            }
            
            Divider()
            
            // Registres 8 bits
            Text("Registres 8 bits")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            HStack(spacing: 20) {
                RegisterCell(name: "A",  value: UInt16(controller.registers.a), digits: 2)
                RegisterCell(name: "B",  value: UInt16(controller.registers.b), digits: 2)
                RegisterCell(name: "DP", value: UInt16(controller.registers.dp), digits: 2)
            }
            
            Divider()
            
            // Drapeaux du registre Condition Code (CC)
            Text(String(format: "Condition Codes (CC = $%02X)", controller.registers.cc))
                .font(.caption)
                .foregroundStyle(.secondary)
            
            FlagsRow(cc: controller.registers.cc)
        }
        .padding()
        .frame(width: 280)
    }
}

private struct RegisterCell: View {
    let name: String
    let value: UInt16
    let digits: Int
    
    var body: some View {
        HStack {
            Text(name)
                .font(.system(.body, design: .monospaced).bold())
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            Text(String(format: "$%0*X", digits, value))
                .font(.system(.body, design: .monospaced))
        }
    }
}

private struct FlagsRow: View {
    let cc: UInt8
    private let flagNames = ["E", "F", "H", "I", "N", "Z", "V", "C"]
    
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<8, id: \.self) { index in
                let bit = 7 - index
                let isSet = (cc & (1 << bit)) != 0
                VStack(spacing: 2) {
                    Text(flagNames[index])
                        .font(.system(.caption2, design: .monospaced).bold())
                    Text(isSet ? "1" : "0")
                        .font(.system(.caption, design: .monospaced))
                        .frame(width: 22, height: 22)
                        .background(isSet ? Color.green.opacity(0.25) : Color.secondary.opacity(0.1))
                        .cornerRadius(4)
                }
            }
        }
    }
}
