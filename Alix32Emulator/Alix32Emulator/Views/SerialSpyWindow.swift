import SwiftUI

struct SerialSpyEntry: Identifiable {
    let id: Int
    let ascii: String
    let hexadecimal: String
    let decimal: String
}

@Observable
final class SerialSpyModel {
    private(set) var sentEntries: [SerialSpyEntry] = []
    private(set) var receivedEntries: [SerialSpyEntry] = []

    func appendSent(_ byte: UInt8) {
        sentEntries.append(makeEntry(byte, index: sentEntries.count))
    }

    func appendReceived(_ byte: UInt8) {
        receivedEntries.append(makeEntry(byte, index: receivedEntries.count))
    }

    func clear() {
        sentEntries.removeAll()
        receivedEntries.removeAll()
    }

    private func makeEntry(_ byte: UInt8, index: Int) -> SerialSpyEntry {
        SerialSpyEntry(
            id: index,
            ascii: (0x20...0x7E).contains(byte)
                ? String(bytes: [byte], encoding: .ascii) ?? "."
                : ".",
            hexadecimal: String(format: "%02X", Int(byte)),
            decimal: String(byte)
        )
    }
}

struct SerialSpyWindow: View {
    @Bindable var spyModel: SerialSpyModel
    let deviceName: String
    let address: UInt16

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(deviceName) — MC6850 $\(String(format: "%04X", address))")
                    .font(.title2.bold())
                Spacer()
                Button("Clear") {
                    spyModel.clear()
                }
            }
            .padding()

            Divider()

            HStack(spacing: 0) {
                SpyByteColumn(title: "Sent", entries: spyModel.sentEntries)
                Divider()
                SpyByteColumn(title: "Received", entries: spyModel.receivedEntries)
            }
        }
        .foregroundStyle(.green)
        .background(.black)
        .preferredColorScheme(.dark)
        .frame(minWidth: 760, minHeight: 420)
    }
}

private struct SpyByteColumn: View {
    let title: String
    let entries: [SerialSpyEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.headline)
                .padding(10)

            HStack {
                header("ASCII")
                header("Hex")
                header("Decimal")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if entries.isEmpty {
                            Text("No data")
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 6)
                        }

                        ForEach(entries) { entry in
                            HStack {
                                value(entry.ascii)
                                value(entry.hexadecimal)
                                value(entry.decimal)
                            }
                            .id(entry.id)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: entries.count) { _, _ in
                    if let lastEntry = entries.last {
                        proxy.scrollTo(lastEntry.id, anchor: .bottom)
                    }
                }
            }
        }
        .font(.system(.body, design: .monospaced))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.caption.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func value(_ text: String) -> some View {
        Text(text)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
