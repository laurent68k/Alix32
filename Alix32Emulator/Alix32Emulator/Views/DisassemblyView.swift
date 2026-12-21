import SwiftUI

struct DisassemblyView: View {
    var controller: EmulatorController

    @State private var baseAddress: UInt16
    @State private var addressInput: String
    @State private var instructions: [DisassembledInstruction] = []

    private let pageSize = 256

    init(controller: EmulatorController) {
        self.controller = controller
        let programCounter = controller.registers.pc
        _baseAddress = State(initialValue: programCounter)
        _addressInput = State(initialValue: String(format: "%04X", programCounter))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MC6809 Disassembly — $\(String(format: "%04X", baseAddress))")
                .font(.headline)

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
                Button("PC") { jump(to: controller.registers.pc) }

                Spacer()

                Button("Refresh") { reloadInstructions() }
            }

            HStack {
                Button("◀ -256 ($0100)") {
                    jump(to: baseAddress &- 0x0100)
                }

                Spacer()

                Text(String(
                    format: "Range: $%04X – $%04X",
                    baseAddress,
                    baseAddress &+ UInt16(pageSize - 1)
                ))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)

                Spacer()

                Button("+256 ($0100) ▶") {
                    jump(to: baseAddress &+ 0x0100)
                }
            }

            Divider()

            Text("ADDR     BYTES                 INSTRUCTION")
                .font(.system(.caption, design: .monospaced).bold())
                .foregroundStyle(.secondary)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(instructions, id: \.address) { instruction in
                        let isProgramCounter = instruction.address == controller.registers.pc

                        HStack(spacing: 12) {
                            Text(String(format: "$%04X", instruction.address))
                                .foregroundStyle(isProgramCounter ? .black : .green)
                                .background(isProgramCounter ? Color.yellow : Color.clear)
                                .frame(width: 58, alignment: .leading)

                            Text(instruction.hexBytes)
                                .foregroundStyle(.secondary)
                                .frame(width: 150, alignment: .leading)

                            Text(instruction.fullText)
                                .foregroundStyle(isProgramCounter ? .yellow : .white)

                            Spacer(minLength: 0)
                        }
                        .font(.system(size: 12, design: .monospaced))
                    }
                }
            }
            .padding(8)
            .background(Color.black.opacity(0.85))
            .cornerRadius(6)
        }
        .padding()
        .frame(width: 660, height: 430)
        .onAppear { reloadInstructions() }
        .onChange(of: controller.registers.pc) { _, _ in
            reloadInstructions()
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
        reloadInstructions()
    }

    private func reloadInstructions() {
        let bytes = controller.readMemory(at: baseAddress, length: pageSize + 5)
        var decoded: [DisassembledInstruction] = []
        var offset = 0

        while offset < pageSize {
            let address = baseAddress &+ UInt16(offset)
            let instruction = Disassembler6809.disassemble(
                at: address,
                bytes: Array(bytes[offset...])
            )
            decoded.append(instruction)
            offset += max(instruction.bytes.count, 1)
        }

        instructions = decoded
    }
}
