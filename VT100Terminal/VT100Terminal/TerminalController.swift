//
//  TerminalController.swift
//  VT100Terminal
//
//  Created by Laurent Favard on 13/12/2026.
//


import Foundation
import Combine
import SwiftTerm
import AppKit

// MARK: - Terminal Controller

@MainActor
final class TerminalController: NSObject, ObservableObject, TerminalViewDelegate {

    // MARK: Published Properties

    @Published private(set) var terminalTitle = "ALIX-32 MONITOR"
    @Published private(set) var lastError: String?

    // MARK: Dependencies

    let serialManager: SerialManager
    private let spyModel: SpyModel?

    // MARK: Terminal

    private weak var terminalView: TerminalView?

    // MARK: Initialization

    init(serialManager: SerialManager? = nil, spyModel: SpyModel? = nil) {
        self.serialManager = serialManager ?? SerialManager()
        self.spyModel = spyModel
        super.init()

        configureSerialReception()
    }
    // MARK: Terminal Attachment

    /// Attaches a SwiftTerm view to this controller.
    func attach(to terminalView: TerminalView) {

        self.terminalView = terminalView

        terminalView.terminalDelegate = self
    }

    /// Detaches the terminal view.
    func detach() {

        terminalView?.terminalDelegate = nil
        terminalView = nil
    }

    // MARK: Serial Reception

    private func configureSerialReception() {

        serialManager.onReceive = { [weak self] data in
            self?.receive(data)
        }
    }

    /// Forwards received serial bytes to SwiftTerm.
    private func receive(_ data: Data) {

        spyModel?.appendReceived(data)

        guard let terminalView else {
            return
        }

        let bytes = [UInt8](data)

        terminalView.feed(byteArray: bytes[...])
    }

    // MARK: Serial Connection

    func refreshPorts() {
        serialManager.refreshPorts()
    }

    func connect(to port: SerialPort) {

        lastError = nil
        serialManager.connect(to: port)

        if let error = serialManager.lastError {
            lastError = error
        }
    }

    func disconnect() {
        serialManager.disconnect()
    }

    // MARK: Serial Transmission

    func send(_ string: String) {
        transmit(Data(string.utf8))
    }

    /// Sends raw bytes to Alix-32.
    private func transmit(_ data: Data) {

        do {
            try serialManager.send(data)
            spyModel?.appendSent(data)
            lastError = nil

        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: TerminalViewDelegate

    /// Receives keyboard input and terminal-generated responses.
    func send(source: TerminalView, data: ArraySlice<UInt8>) {

        transmit(Data(data))
    }

    /// Called when the terminal requests a new window size.
    func sizeChanged(
        source: TerminalView,
        newCols: Int,
        newRows: Int
    ) {
        // Alix-32 currently uses a fixed 80 x 24 terminal.
        // No remote resize negotiation is required.
    }

    /// Handles terminal title changes.
    func setTerminalTitle(
        source: TerminalView,
        title: String
    ) {
        terminalTitle = title
    }

    /// Handles current directory updates.
    func hostCurrentDirectoryUpdate(
        source: TerminalView,
        directory: String?
    ) {
        // Not used by Alix-32 monitor.
    }

    /// Handles terminal scrolling.
    func scrolled(
        source: TerminalView,
        position: Double
    ) {
        // SwiftTerm handles scrolling internally.
    }

    /// Handles OSC 8 hyperlinks.
    func requestOpenLink(
        source: TerminalView,
        link: String,
        params: [String: String]
    ) {
        guard let url = URL(string: link),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme) else {
            return
        }

        NSWorkspace.shared.open(url)
    }

    /// Handles terminal clipboard copy requests.
    func clipboardCopy(
        source: TerminalView,
        content: Data
    ) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(content, forType: .string)
    }

    /// Handles terminal screen updates.
    func rangeChanged(
        source: TerminalView,
        startY: Int,
        endY: Int
    ) {
        // SwiftTerm manages screen rendering.
    }
}

