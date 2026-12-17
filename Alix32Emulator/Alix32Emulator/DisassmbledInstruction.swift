//
//  DisassmbledInstruction.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 01/12/2026.
//

import Foundation

struct DisassembledInstruction {
    let address: UInt16
    let bytes: [UInt8]
    let mnemonic: String
    let operand: String
    
    var hexBytes: String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
    
    var fullText: String {
        operand.isEmpty ? mnemonic : "\(mnemonic) \(operand)"
    }
}

enum Disassembler6809 {
    
    enum Mode {
        case inh, imm8, imm16, dir, ext, rel8, rel16, idx, regPair, stackS, stackU
    }
    
    static func disassemble(at pc: UInt16, bytes: [UInt8]) -> DisassembledInstruction {
        guard !bytes.isEmpty else {
            return DisassembledInstruction(address: pc, bytes: [], mnemonic: "???", operand: "")
        }
        
        var cursor = 0
        func nextByte() -> UInt8 {
            guard cursor < bytes.count else { return 0 }
            let b = bytes[cursor]
            cursor += 1
            return b
        }
        func nextWord() -> UInt16 {
            let hi = UInt16(nextByte())
            let lo = UInt16(nextByte())
            return (hi << 8) | lo
        }
        
        let op1 = nextByte()
        var page: UInt8 = 0
        var opcode = op1
        
        if op1 == 0x10 || op1 == 0x11 {
            page = op1
            opcode = nextByte()
        }
        
        guard let (mnem, mode) = lookup(page: page, opcode: opcode) else {
            return DisassembledInstruction(
                address: pc,
                bytes: Array(bytes[0..<cursor]),
                mnemonic: "FCB",
                operand: String(format: "$%02X", opcode)
            )
        }
        
        var operand = ""
        switch mode {
        case .inh:
            operand = ""
        case .imm8:
            operand = String(format: "#$%02X", nextByte())
        case .imm16:
            operand = String(format: "#$%04X", nextWord())
        case .dir:
            operand = String(format: "<$%02X", nextByte())
        case .ext:
            operand = String(format: "$%04X", nextWord())
        case .rel8:
            let offset = Int8(bitPattern: nextByte())
            let target = UInt16(truncatingIfNeeded: Int(pc) + cursor + Int(offset))
            operand = String(format: "$%04X", target)
        case .rel16:
            let offset = Int16(bitPattern: nextWord())
            let target = UInt16(truncatingIfNeeded: Int(pc) + cursor + Int(offset))
            operand = String(format: "$%04X", target)
        case .regPair:
            let post = nextByte()
            let regs = ["D","X","Y","U","S","PC","?","?","A","B","CC","DP","?","?","?","?"]
            operand = "\(regs[Int(post >> 4)]),\(regs[Int(post & 0x0F)])"
        case .stackS, .stackU:
            let mask = nextByte()
            let names = ["CC", "A", "B", "DP", "X", "Y", mode == .stackS ? "U" : "S", "PC"]
            let list = (0..<8).compactMap { (mask & (1 << $0)) != 0 ? names[$0] : nil }
            operand = list.isEmpty ? "#$00" : list.joined(separator: ",")
        case .idx:
            operand = decodeIndexed(nextByte: nextByte, nextWord: nextWord, pcAfterOp: { UInt16(truncatingIfNeeded: Int(pc) + cursor) })
        }
        
        return DisassembledInstruction(
            address: pc,
            bytes: Array(bytes[0..<cursor]),
            mnemonic: mnem,
            operand: operand
        )
    }
    
    private static func decodeIndexed(nextByte: () -> UInt8, nextWord: () -> UInt16, pcAfterOp: () -> UInt16) -> String {
        let post = nextByte()
        let regNames = ["X", "Y", "U", "S"]
        let reg = regNames[Int((post >> 5) & 0x03)]
        
        if (post & 0x80) == 0 {
            var off = Int(post & 0x1F)
            if (off & 0x10) != 0 { off -= 32 }
            return "\(off),\(reg)"
        }
        
        let indirect = (post & 0x10) != 0
        let submode = post & 0x0F
        let inner: String
        switch submode {
        case 0x00: inner = ",\(reg)+"
        case 0x01: inner = ",\(reg)++"
        case 0x02: inner = ",-\(reg)"
        case 0x03: inner = ",--\(reg)"
        case 0x04: inner = ",\(reg)"
        case 0x05: inner = "B,\(reg)"
        case 0x06: inner = "A,\(reg)"
        case 0x08: inner = "\(Int8(bitPattern: nextByte())),\(reg)"
        case 0x09: inner = "\(Int16(bitPattern: nextWord())),\(reg)"
        case 0x0B: inner = "D,\(reg)"
        case 0x0C:
            let off = Int8(bitPattern: nextByte())
            let target = UInt16(truncatingIfNeeded: Int(pcAfterOp()) + Int(off))
            inner = String(format: "$%04X,PCR", target)
        case 0x0D:
            let off = Int16(bitPattern: nextWord())
            let target = UInt16(truncatingIfNeeded: Int(pcAfterOp()) + Int(off))
            inner = String(format: "$%04X,PCR", target)
        case 0x0F:
            inner = String(format: "$%04X", nextWord())
        default:
            inner = "???,\(reg)"
        }
        return indirect ? "[\(inner)]" : inner
    }
    
    // Table des opcodes principaux du MC6809
    private static func lookup(page: UInt8, opcode: UInt8) -> (String, Mode)? {
        if page == 0x10 {
            switch opcode {
            case 0x21: return ("LBRN", .rel16); case 0x22: return ("LBHI", .rel16)
            case 0x23: return ("LBLS", .rel16); case 0x24: return ("LBCC", .rel16)
            case 0x25: return ("LBCS", .rel16); case 0x26: return ("LBNE", .rel16)
            case 0x27: return ("LBEQ", .rel16); case 0x28: return ("LBVC", .rel16)
            case 0x29: return ("LBVS", .rel16); case 0x2A: return ("LBPL", .rel16)
            case 0x2B: return ("LBMI", .rel16); case 0x2C: return ("LBGE", .rel16)
            case 0x2D: return ("LBLT", .rel16); case 0x2E: return ("LBGT", .rel16)
            case 0x2F: return ("LBLE", .rel16); case 0x3F: return ("SWI2", .inh)
            case 0x83: return ("CMPD", .imm16); case 0x8C: return ("CMPY", .imm16)
            case 0x8E: return ("LDY", .imm16);  case 0x93: return ("CMPD", .dir)
            case 0x9C: return ("CMPY", .dir);   case 0x9E: return ("LDY", .dir)
            case 0x9F: return ("STY", .dir);    case 0xA3: return ("CMPD", .idx)
            case 0xAC: return ("CMPY", .idx);   case 0xAE: return ("LDY", .idx)
            case 0xAF: return ("STY", .idx);    case 0xB3: return ("CMPD", .ext)
            case 0xBC: return ("CMPY", .ext);   case 0xBE: return ("LDY", .ext)
            case 0xBF: return ("STY", .ext);    case 0xCE: return ("LDS", .imm16)
            case 0xDE: return ("LDS", .dir);    case 0xDF: return ("STS", .dir)
            case 0xEE: return ("LDS", .idx);    case 0xEF: return ("STS", .idx)
            case 0xFE: return ("LDS", .ext);    case 0xFF: return ("STS", .ext)
            default: return nil
            }
        }
        if page == 0x11 {
            switch opcode {
            case 0x3F: return ("SWI3", .inh)
            case 0x83: return ("CMPU", .imm16); case 0x8C: return ("CMPS", .imm16)
            case 0x93: return ("CMPU", .dir);   case 0x9C: return ("CMPS", .dir)
            case 0xA3: return ("CMPU", .idx);   case 0xAC: return ("CMPS", .idx)
            case 0xB3: return ("CMPU", .ext);   case 0xBC: return ("CMPS", .ext)
            default: return nil
            }
        }
        
        // Page $00 (standard one-byte opcodes)
        switch opcode {
        case 0x00: return ("NEG", .dir);  case 0x03: return ("COM", .dir)
        case 0x04: return ("LSR", .dir);  case 0x06: return ("ROR", .dir)
        case 0x07: return ("ASR", .dir);  case 0x08: return ("ASL", .dir)
        case 0x09: return ("ROL", .dir);  case 0x0A: return ("DEC", .dir)
        case 0x0C: return ("INC", .dir);  case 0x0D: return ("TST", .dir)
        case 0x0E: return ("JMP", .dir);  case 0x0F: return ("CLR", .dir)
        case 0x12: return ("NOP", .inh);  case 0x13: return ("SYNC", .inh)
        case 0x16: return ("LBRA", .rel16); case 0x17: return ("LBSR", .rel16)
        case 0x19: return ("DAA", .inh);  case 0x1A: return ("ORCC", .imm8)
        case 0x1C: return ("ANDCC", .imm8); case 0x1D: return ("SEX", .inh)
        case 0x1E: return ("EXG", .regPair); case 0x1F: return ("TFR", .regPair)
        case 0x20: return ("BRA", .rel8); case 0x21: return ("BRN", .rel8)
        case 0x22: return ("BHI", .rel8); case 0x23: return ("BLS", .rel8)
        case 0x24: return ("BCC", .rel8); case 0x25: return ("BCS", .rel8)
        case 0x26: return ("BNE", .rel8); case 0x27: return ("BEQ", .rel8)
        case 0x28: return ("BVC", .rel8); case 0x29: return ("BVS", .rel8)
        case 0x2A: return ("BPL", .rel8); case 0x2B: return ("BMI", .rel8)
        case 0x2C: return ("BGE", .rel8); case 0x2D: return ("BLT", .rel8)
        case 0x2E: return ("BGT", .rel8); case 0x2F: return ("BLE", .rel8)
        case 0x30: return ("LEAX", .idx); case 0x31: return ("LEAY", .idx)
        case 0x32: return ("LEAS", .idx); case 0x33: return ("LEAU", .idx)
        case 0x34: return ("PSHS", .stackS); case 0x35: return ("PULS", .stackS)
        case 0x36: return ("PSHU", .stackU); case 0x37: return ("PULU", .stackU)
        case 0x39: return ("RTS", .inh);  case 0x3A: return ("ABX", .inh)
        case 0x3B: return ("RTI", .inh);  case 0x3C: return ("CWAI", .imm8)
        case 0x3D: return ("MUL", .inh);  case 0x3F: return ("SWI", .inh)
        case 0x40: return ("NEGA", .inh); case 0x43: return ("COMA", .inh)
        case 0x44: return ("LSRA", .inh); case 0x46: return ("RORA", .inh)
        case 0x47: return ("ASRA", .inh); case 0x48: return ("ASLA", .inh)
        case 0x49: return ("ROLA", .inh); case 0x4A: return ("DECA", .inh)
        case 0x4C: return ("INCA", .inh); case 0x4D: return ("TSTA", .inh)
        case 0x4F: return ("CLRA", .inh)
        case 0x50: return ("NEGB", .inh); case 0x53: return ("COMB", .inh)
        case 0x54: return ("LSRB", .inh); case 0x56: return ("RORB", .inh)
        case 0x57: return ("ASRB", .inh); case 0x58: return ("ASLB", .inh)
        case 0x59: return ("ROLB", .inh); case 0x5A: return ("DECB", .inh)
        case 0x5C: return ("INCB", .inh); case 0x5D: return ("TSTB", .inh)
        case 0x5F: return ("CLRB", .inh)
        case 0x60: return ("NEG", .idx);  case 0x63: return ("COM", .idx)
        case 0x64: return ("LSR", .idx);  case 0x66: return ("ROR", .idx)
        case 0x67: return ("ASR", .idx);  case 0x68: return ("ASL", .idx)
        case 0x69: return ("ROL", .idx);  case 0x6A: return ("DEC", .idx)
        case 0x6C: return ("INC", .idx);  case 0x6D: return ("TST", .idx)
        case 0x6E: return ("JMP", .idx);  case 0x6F: return ("CLR", .idx)
        case 0x70: return ("NEG", .ext);  case 0x73: return ("COM", .ext)
        case 0x74: return ("LSR", .ext);  case 0x76: return ("ROR", .ext)
        case 0x77: return ("ASR", .ext);  case 0x78: return ("ASL", .ext)
        case 0x79: return ("ROL", .ext);  case 0x7A: return ("DEC", .ext)
        case 0x7C: return ("INC", .ext);  case 0x7D: return ("TST", .ext)
        case 0x7E: return ("JMP", .ext);  case 0x7F: return ("CLR", .ext)
        case 0x80: return ("SUBA", .imm8); case 0x81: return ("CMPA", .imm8)
        case 0x82: return ("SBCA", .imm8); case 0x83: return ("SUBD", .imm16)
        case 0x84: return ("ANDA", .imm8); case 0x85: return ("BITA", .imm8)
        case 0x86: return ("LDA", .imm8);  case 0x88: return ("EORA", .imm8)
        case 0x89: return ("ADCA", .imm8); case 0x8A: return ("ORA", .imm8)
        case 0x8B: return ("ADDA", .imm8); case 0x8C: return ("CMPX", .imm16)
        case 0x8D: return ("BSR", .rel8);  case 0x8E: return ("LDX", .imm16)
        case 0x90: return ("SUBA", .dir);  case 0x91: return ("CMPA", .dir)
        case 0x92: return ("SBCA", .dir);  case 0x93: return ("SUBD", .dir)
        case 0x94: return ("ANDA", .dir);  case 0x95: return ("BITA", .dir)
        case 0x96: return ("LDA", .dir);   case 0x97: return ("STA", .dir)
        case 0x98: return ("EORA", .dir);  case 0x99: return ("ADCA", .dir)
        case 0x9A: return ("ORA", .dir);   case 0x9B: return ("ADDA", .dir)
        case 0x9C: return ("CMPX", .dir);  case 0x9D: return ("JSR", .dir)
        case 0x9E: return ("LDX", .dir);   case 0x9F: return ("STX", .dir)
        case 0xA0: return ("SUBA", .idx);  case 0xA1: return ("CMPA", .idx)
        case 0xA2: return ("SBCA", .idx);  case 0xA3: return ("SUBD", .idx)
        case 0xA4: return ("ANDA", .idx);  case 0xA5: return ("BITA", .idx)
        case 0xA6: return ("LDA", .idx);   case 0xA7: return ("STA", .idx)
        case 0xA8: return ("EORA", .idx);  case 0xA9: return ("ADCA", .idx)
        case 0xAA: return ("ORA", .idx);   case 0xAB: return ("ADDA", .idx)
        case 0xAC: return ("CMPX", .idx);  case 0xAD: return ("JSR", .idx)
        case 0xAE: return ("LDX", .idx);   case 0xAF: return ("STX", .idx)
        case 0xB0: return ("SUBA", .ext);  case 0xB1: return ("CMPA", .ext)
        case 0xB2: return ("SBCA", .ext);  case 0xB3: return ("SUBD", .ext)
        case 0xB4: return ("ANDA", .ext);  case 0xB5: return ("BITA", .ext)
        case 0xB6: return ("LDA", .ext);   case 0xB7: return ("STA", .ext)
        case 0xB8: return ("EORA", .ext);  case 0xB9: return ("ADCA", .ext)
        case 0xBA: return ("ORA", .ext);   case 0xBB: return ("ADDA", .ext)
        case 0xBC: return ("CMPX", .ext);  case 0xBD: return ("JSR", .ext)
        case 0xBE: return ("LDX", .ext);   case 0xBF: return ("STX", .ext)
        case 0xC0: return ("SUBB", .imm8); case 0xC1: return ("CMPB", .imm8)
        case 0xC2: return ("SBCB", .imm8); case 0xC3: return ("ADDD", .imm16)
        case 0xC4: return ("ANDB", .imm8); case 0xC5: return ("BITB", .imm8)
        case 0xC6: return ("LDB", .imm8);  case 0xC8: return ("EORB", .imm8)
        case 0xC9: return ("ADCB", .imm8); case 0xCA: return ("ORB", .imm8)
        case 0xCB: return ("ADDB", .imm8); case 0xCC: return ("LDD", .imm16)
        case 0xCE: return ("LDU", .imm16); case 0xD0: return ("SUBB", .dir)
        case 0xD1: return ("CMPB", .dir);  case 0xD2: return ("SBCB", .dir)
        case 0xD3: return ("ADDD", .dir);  case 0xD4: return ("ANDB", .dir)
        case 0xD5: return ("BITB", .dir);  case 0xD6: return ("LDB", .dir)
        case 0xD7: return ("STB", .dir);   case 0xD8: return ("EORB", .dir)
        case 0xD9: return ("ADCB", .dir);  case 0xDA: return ("ORB", .dir)
        case 0xDB: return ("ADDB", .dir);  case 0xDC: return ("LDD", .dir)
        case 0xDD: return ("STD", .dir);   case 0xDE: return ("LDU", .dir)
        case 0xDF: return ("STU", .dir);   case 0xE0: return ("SUBB", .idx)
        case 0xE1: return ("CMPB", .idx);  case 0xE2: return ("SBCB", .idx)
        case 0xE3: return ("ADDD", .idx);  case 0xE4: return ("ANDB", .idx)
        case 0xE5: return ("BITB", .idx);  case 0xE6: return ("LDB", .idx)
        case 0xE7: return ("STB", .idx);   case 0xE8: return ("EORB", .idx)
        case 0xE9: return ("ADCB", .idx);  case 0xEA: return ("ORB", .idx)
        case 0xEB: return ("ADDB", .idx);  case 0xEC: return ("LDD", .idx)
        case 0xED: return ("STD", .idx);   case 0xEE: return ("LDU", .idx)
        case 0xEF: return ("STU", .idx);   case 0xF0: return ("SUBB", .ext)
        case 0xF1: return ("CMPB", .ext);  case 0xF2: return ("SBCB", .ext)
        case 0xF3: return ("ADDD", .ext);  case 0xF4: return ("ANDB", .ext)
        case 0xF5: return ("BITB", .ext);  case 0xF6: return ("LDB", .ext)
        case 0xF7: return ("STB", .ext);   case 0xF8: return ("EORB", .ext)
        case 0xF9: return ("ADCB", .ext);  case 0xFA: return ("ORB", .ext)
        case 0xFB: return ("ADDB", .ext);  case 0xFC: return ("LDD", .ext)
        case 0xFD: return ("STD", .ext);   case 0xFE: return ("LDU", .ext)
        case 0xFF: return ("STU", .ext)
        default: return nil
        }
    }
}
