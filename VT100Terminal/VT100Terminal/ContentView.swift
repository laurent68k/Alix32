//
//  ContentView.swift
//  VT100Terminal
//
//  Created by Laurent Favard on 13/12/2026.
//

import SwiftUI

struct ContentView: View {

    @StateObject private var serial: SerialManager
    @StateObject private var controller: TerminalController

    @State private var selectedPort: SerialPort?
    @State private var selectedTheme: TerminalTheme = .dec
    @Environment(\.openWindow) private var openWindow

    init(spyModel: SpyModel) {
        let serialManager = SerialManager()
        _serial = StateObject(wrappedValue: serialManager)
        _controller = StateObject(
            wrappedValue: TerminalController(
                serialManager: serialManager,
                spyModel: spyModel
            )
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            
            HStack {
                Picker("Port", selection: $selectedPort) {
                    ForEach(serial.availablePorts) { port in
                        Text(port.name).tag(Optional(port))
                    }
                }
                .frame(width: 220)
                .disabled(serial.isConnected)

                Button("Refresh") {
                    serial.refreshPorts()
                }
                .buttonStyle(.bordered)

                Picker("Baud rate", selection: $serial.configuration.baudRate) {
                    ForEach(SerialConfiguration.supportedBaudRates, id: \.self) { rate in
                        Text("\(rate)").tag(rate)
                    }
                }
                .frame(width: 150)
                .disabled(serial.isConnected)

                Picker("Parity", selection: $serial.configuration.parity) {
                    ForEach(SerialParity.allCases) { parity in
                        Text(parity.title).tag(parity)
                    }
                }
                .frame(width: 130)
                .disabled(serial.isConnected)

                Button(serial.isConnected ? "Disconnect" : "Connect") {
                    if serial.isConnected {
                        controller.disconnect()
                    } else if let port = selectedPort {
                        controller.connect(to: port)
                    }
                }
                .disabled(!serial.isConnected && selectedPort == nil)
                .buttonStyle(.borderedProminent)
                .tint(serial.isConnected ? .red : .green)

                Button("Spy") {
                    openWindow(id: "spy")
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 16)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Picker("Theme", selection: $selectedTheme) {
                    ForEach(TerminalTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                .frame(width: 200)

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 4) {
                Text(serial.isConnected ? "Connected" : "Disconnected")
                    .foregroundStyle(serial.isConnected ? .green : .red)
                    .frame(maxWidth: .infinity, alignment: .center)

                if let error = controller.lastError ?? serial.lastError {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding()

            Divider()

            ZStack(alignment: .center) {
                Color(nsColor: selectedTheme.windowBackgroundColor)

                ZStack(alignment: .topLeading) {
                    Image("VT100MonitorFrame")
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 730, height: 520)

                    TerminalContainer(controller: controller, theme: selectedTheme)
                        .fixedSize()
                        .offset(x: 45, y: 40)
                }
                .frame(width: 730, height: 520)
            }
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .center
            )
        }
        .frame(minWidth: 900, maxWidth: .infinity, minHeight: 660)
        .foregroundStyle(.white)
        .tint(.green)
        .preferredColorScheme(.dark)
        .background(
            Color(nsColor: selectedTheme.windowBackgroundColor)
                .ignoresSafeArea()
        )
        .onAppear {
            selectedPort = serial.availablePorts.first
        }
    }
}
