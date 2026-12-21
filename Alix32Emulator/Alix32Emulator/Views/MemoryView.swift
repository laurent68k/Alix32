//
//  MemoryView.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 01/12/2026.
//

import Foundation
import SwiftUI

struct MemoryView: View {
    var controller: EmulatorController
    let deviceName: String
    let componentAddress: UInt16
    
    @State private var baseAddress: UInt16
    @State private var addressInput: String
    @State private var bytes: [UInt8] = Array(repeating: 0, count: 256)
    
    private let pageSize = 256 // 16 rows of 16 bytes

    init(controller: EmulatorController, target: HardwareComponentWindowTarget) {
        self.controller = controller
        deviceName = target.name
        componentAddress = target.address
        _baseAddress = State(initialValue: target.address)
        _addressInput = State(initialValue: String(format: "%04X", target.address))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(deviceName) — $\(String(format: "%04X", baseAddress))")
                .font(.headline)

            // 1. Address navigation and quick access
            HStack(spacing: 8) {
                Text("Address ($):")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                TextField("0000", text: $addressInput)
                    .font(.system(.body, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 72)
                    .onSubmit { jumpToInput() }
                
                Button("Go") { jumpToInput() }
                
                Divider().frame(height: 16)
                
                Button(deviceName) { jump(to: componentAddress) }
                Button("Vectors")  { jump(to: 0xFFF0) }
                Button("PC")        { jump(to: controller.registers.pc) }
                Button("S")         { jump(to: controller.registers.s) }
                
                Spacer()
                
                Button("Refresh") { reloadMemory() }
            }
            
            // 2. Previous / next page navigation
            HStack {
                Button("◀ -256 ($0100)") {
                    jump(to: baseAddress &- 0x0100)
                }
                Button("-16 ($10)") {
                    jump(to: baseAddress &- 0x0010)
                }
                
                Spacer()
                
                Text(String(format: "Range: $%04X – $%04X", baseAddress, baseAddress &+ UInt16(pageSize - 1)))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                Button("+16 ($10)") {
                    jump(to: baseAddress &+ 0x0010)
                }
                Button("+256 ($0100) ▶") {
                    jump(to: baseAddress &+ 0x0100)
                }
            }
            
            Divider()
            
            // 3. Column header
            Text("ADDR   00 01 02 03 04 05 06 07  08 09 0A 0B 0C 0D 0E 0F   ASCII")
                .font(.system(.caption, design: .monospaced).bold())
                .foregroundStyle(.secondary)
            
            // 4. Hexadecimal + ASCII grid (16 rows x 16 bytes)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(0..<16, id: \.self) { row in
                        let rowOffset = row * 16
                        let rowAddr = baseAddress &+ UInt16(rowOffset)
                        let rowBytes = Array(bytes[rowOffset..<min(rowOffset + 16, bytes.count)])
                        
                        MemoryRowView(
                            address: rowAddr,
                            bytes: rowBytes,
                            pc: controller.registers.pc
                        ) { targetAddress, newByte in
                            controller.writeMemory(byte: newByte, at: targetAddress)
                            reloadMemory()
                        }
                    }
                }
            }
            .padding(8)
            .background(Color.black.opacity(0.85))
            .cornerRadius(6)
        }
        .padding()
        .frame(width: 660, height: 430)
        .onAppear { reloadMemory() }
        // Automatically refresh the memory view whenever registers change (Step, Pause, Reset)
        .onChange(of: controller.registers.pc) { _, _ in
            reloadMemory()
        }
    }
    
    private func jumpToInput() {
        let cleaned = addressInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "0x", with: "")
        
        if let value = UInt16(cleaned, radix: 16) {
            jump(to: value)
        }
    }
    
    private func jump(to address: UInt16) {
        baseAddress = address
        addressInput = String(format: "%04X", address)
        reloadMemory()
    }
    
    private func reloadMemory() {
        bytes = controller.readMemory(at: baseAddress, length: pageSize)
    }
}

private struct MemoryRowView: View {
    let address: UInt16
    let bytes: [UInt8]
    let pc: UInt16
    var onEditByte: (UInt16, UInt8) -> Void
    
    @State private var editingCol: Int? = nil
    @State private var hexInput: String = ""
    
    var body: some View {
        HStack(spacing: 0) {
            // Row start address
            Text(String(format: "$%04X  ", address))
                .foregroundStyle(.green)
            
            // 16 clickable bytes
            ForEach(0..<16, id: \.self) { col in
                let byteAddr = address &+ UInt16(col)
                let val = col < bytes.count ? bytes[col] : 0
                let isPC = (byteAddr == pc)
                
                Text(String(format: "%02X", val))
                    .foregroundStyle(isPC ? .black : .white)
                    .background(isPC ? Color.yellow : Color.clear)
                    .cornerRadius(2)
                    .onTapGesture {
                        hexInput = String(format: "%02X", val)
                        editingCol = col
                    }
                    .popover(isPresented: Binding(
                        get: { editingCol == col },
                        set: { if !$0 { editingCol = nil } }
                    ), arrowEdge: .bottom) {
                        VStack(spacing: 8) {
                            Text(String(format: "Edit $%04X", byteAddr))
                                .font(.caption.bold())
                            
                            TextField("00", text: $hexInput)
                                .font(.system(.body, design: .monospaced))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 60)
                                .multilineTextAlignment(.center)
                                .onSubmit {
                                    commitEdit(address: byteAddr)
                                }
                            
                            HStack(spacing: 8) {
                                Button("Cancel") { editingCol = nil }
                                Button("OK") { commitEdit(address: byteAddr) }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(10)
                    }
                
                Text(col == 7 ? "  " : " ")
            }
            
            Text(" ")
            
            // Printable ASCII representation
            Text(asciiString)
                .foregroundStyle(.cyan)
        }
        .font(.system(size: 12, design: .monospaced))
    }
    
    private func commitEdit(address: UInt16) {
        let cleaned = hexInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "0x", with: "")
        
        if let newByte = UInt8(cleaned, radix: 16) {
            onEditByte(address, newByte)
        }
        editingCol = nil
    }
    
    private var asciiString: String {
        String(bytes.map { byte in
            (byte >= 0x20 && byte <= 0x7E) ? Character(UnicodeScalar(byte)) : "."
        })
    }
}

