import Combine
import SwiftUI

struct SpyEntry: Identifiable {
    let id: Int
    let ascii: String
    let hexadecimal: String
    let decimal: String
}

@MainActor
final class SpyModel: ObservableObject {
    @Published private(set) var sentEntries: [SpyEntry] = []
    @Published private(set) var receivedEntries: [SpyEntry] = []

    func appendSent(_ data: Data) {
        sentEntries.append(contentsOf: makeEntries(data, startingAt: sentEntries.count))
    }

    func appendReceived(_ data: Data) {
        receivedEntries.append(contentsOf: makeEntries(data, startingAt: receivedEntries.count))
    }

    func clear() {
        sentEntries.removeAll()
        receivedEntries.removeAll()
    }

    private func makeEntries(_ data: Data, startingAt startingIndex: Int) -> [SpyEntry] {
        data.enumerated().map { offset, byte in
            SpyEntry(
                id: startingIndex + offset,
                ascii: (0x20...0x7E).contains(byte)
                    ? String(bytes: [byte], encoding: .ascii) ?? "."
                    : ".",
                hexadecimal: String(format: "%02X", Int(byte)),
                decimal: String(byte)
            )
        }
    }
}

struct SpyWindow: View {
    @ObservedObject var spyModel: SpyModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Spy")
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
    }
}

private struct SpyByteColumn: View {
    let title: String
    let entries: [SpyEntry]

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
