import SwiftUI

struct MC6821View: View {
    var controller: EmulatorController
    let target: HardwareComponentWindowTarget?

    var body: some View {
        let states = controller.mc6821States.filter { state in
            target == nil || state.address == target?.address
        }
        Group {
            if states.isEmpty {
                ContentUnavailableView(
                    "No MC6821 configured",
                    systemImage: "cpu"
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(states) { state in
                            MC6821DeviceView(state: state, name: target?.name) { port, bit, high in
                                controller.setMC6821Pin(
                                    address: state.address,
                                    port: port,
                                    bit: bit,
                                    high: high
                                )
                            }
                        }
                    }
                    .padding()
                }
            }
        }
        .frame(minWidth: 620, minHeight: 300)
    }

    init(controller: EmulatorController, target: HardwareComponentWindowTarget? = nil) {
        self.controller = controller
        self.target = target
    }
}

private struct MC6821DeviceView: View {
    let state: MC6821State
    let name: String?
    let setPin: (MC6821Port, Int, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(name.map { "\($0) — " } ?? "")MC6821 — $\(String(format: "%04X", state.address))")
                .font(.headline)

            MC6821PortView(
                title: "PORT A",
                direction: state.portADirection,
                input: state.portAInput,
                output: state.portAOutput
            ) { bit, high in
                setPin(.a, bit, high)
            }

            MC6821PortView(
                title: "PORT B",
                direction: state.portBDirection,
                input: state.portBInput,
                output: state.portBOutput
            ) { bit, high in
                setPin(.b, bit, high)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct MC6821PortView: View {
    let title: String
    let direction: UInt8
    let input: UInt8
    let output: UInt8
    let setPin: (Int, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.bold())
                Spacer()
                Text(String(format: "DDR $%02X", direction))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                ForEach((0..<8).reversed(), id: \.self) { bit in
                    let mask = UInt8(1 << bit)
                    let isOutput = direction & mask != 0
                    let isHigh = (isOutput ? output : input) & mask != 0

                    Button {
                        setPin(bit, !isHigh)
                    } label: {
                        VStack(spacing: 3) {
                            Text("P\(title.last ?? "A")\(bit)")
                                .font(.system(.caption2, design: .monospaced))
                            Text(isHigh ? "1" : "0")
                                .font(.system(.body, design: .monospaced).bold())
                            Text(isOutput ? "OUT" : "IN")
                                .font(.system(size: 9, design: .monospaced))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(isHigh ? Color.green.opacity(0.2) : Color.secondary.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .disabled(isOutput)
                    .accessibilityLabel("Port \(title), pin \(bit), \(isOutput ? "output" : "input"), \(isHigh ? "high" : "low")")
                }
            }
        }
    }
}
