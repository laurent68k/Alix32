//
//  SerialManager.swift
//  VT100Terminal
//
//  Created by Laurent Favard on 13/12/2026.
//


import Foundation
import Combine
import Darwin
import Dispatch

// MARK: - Serial Port

struct SerialPort: Identifiable, Hashable {
    let path: String

    var id: String { path }

    var name: String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

// MARK: - Serial Configuration

struct SerialConfiguration {
    var baudRate: Int = 115200
    var parity: SerialParity = .none

    static let supportedBaudRates = [9600, 19200, 38400, 57600, 115200]
}

enum SerialParity: String, CaseIterable, Identifiable {
    case none
    case even
    case odd

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .even: return "Even"
        case .odd: return "Odd"
        }
    }
}

// MARK: - Serial Errors

enum SerialError: LocalizedError {
    case openFailed(String)
    case configurationFailed(String)
    case unsupportedBaudRate(Int)
    case notConnected
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .openFailed(let message):
            return "Unable to open port: \(message)"

        case .configurationFailed(let message):
            return "Serial configuration error: \(message)"

        case .unsupportedBaudRate(let rate):
            return "Unsupported baud rate: \(rate)"

        case .notConnected:
            return "No serial port connected."

        case .writeFailed(let message):
            return "Serial write error: \(message)"
        }
    }
}

// MARK: - Serial Manager

@MainActor
final class SerialManager: ObservableObject {

    // MARK: Published Properties

    @Published private(set) var availablePorts: [SerialPort] = []
    @Published private(set) var isConnected = false
    @Published private(set) var connectedPort: SerialPort?
    @Published private(set) var lastError: String?

    // MARK: Configuration

    @Published var configuration = SerialConfiguration()

    // MARK: Data Callback

    /// Called whenever data is received from the serial port.
    var onReceive: ((Data) -> Void)?

    // MARK: Private Properties

    private var fileDescriptor: Int32 = -1
    private var readSource: DispatchSourceRead?

    private let readQueue = DispatchQueue(
        label: "com.alixterminal.serial.read",
        qos: .userInitiated
    )

    // MARK: Initialization

    init() {
        refreshPorts()
    }

    // MARK: Port Discovery

    /// Lists available macOS serial ports.
    func refreshPorts() {

        let directory = "/dev"

        do {
            let entries = try FileManager.default.contentsOfDirectory(
                atPath: directory
            )

            availablePorts = entries
                .filter { $0.hasPrefix("cu.") }
                .map { SerialPort(path: "\(directory)/\($0)") }
                .sorted { $0.name < $1.name }

        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: Connection

    /// Opens and configures a serial port.
    func connect(to port: SerialPort) {

        disconnect()

        lastError = nil

        let fd = Darwin.open(
            port.path,
            O_RDWR | O_NOCTTY | O_NONBLOCK
        )

        guard fd >= 0 else {
            lastError = SerialError.openFailed(
                String(cString: strerror(errno))
            ).localizedDescription
            return
        }

        do {
            try configurePort(fd)

            fileDescriptor = fd
            connectedPort = port
            isConnected = true

            startReading(fd: fd)

        } catch {
            Darwin.close(fd)
            lastError = error.localizedDescription
        }
    }

    /// Closes the current serial connection.
    func disconnect() {

        if let source = readSource {
            source.cancel()
            readSource = nil
        } else if fileDescriptor >= 0 {
            Darwin.close(fileDescriptor)
        }

        fileDescriptor = -1
        connectedPort = nil
        isConnected = false
    }

    // MARK: Serial Configuration

    private func configurePort(_ fd: Int32) throws {

        var settings = termios()

        guard tcgetattr(fd, &settings) == 0 else {
            throw SerialError.configurationFailed(
                String(cString: strerror(errno))
            )
        }

        // Raw mode: no terminal processing.
        cfmakeraw(&settings)

        // Use 8 data bits and 1 stop bit, with the selected parity.
        settings.c_cflag &= ~tcflag_t(CSIZE)
        settings.c_cflag |= tcflag_t(CS8 | CLOCAL | CREAD)
        settings.c_cflag &= ~tcflag_t(PARENB | PARODD | CSTOPB)

        switch configuration.parity {
        case .none:
            break
        case .even:
            settings.c_cflag |= tcflag_t(PARENB)
        case .odd:
            settings.c_cflag |= tcflag_t(PARENB | PARODD)
        }

        // Disable hardware flow control.
        settings.c_cflag &= ~tcflag_t(CRTSCTS)

        // Disable software flow control.
        settings.c_iflag &= ~tcflag_t(IXON | IXOFF | IXANY)

        // Non-blocking reads.
        settings.c_cc.16 = 0
        settings.c_cc.17 = 0

        let speed = try baudRateValue(configuration.baudRate)

        guard cfsetispeed(&settings, speed) == 0,
              cfsetospeed(&settings, speed) == 0 else {
            throw SerialError.configurationFailed(
                String(cString: strerror(errno))
            )
        }

        guard tcsetattr(fd, TCSANOW, &settings) == 0 else {
            throw SerialError.configurationFailed(
                String(cString: strerror(errno))
            )
        }
    }

    private func baudRateValue(_ baudRate: Int) throws -> speed_t {

        switch baudRate {
        case 9600:   return speed_t(B9600)
        case 19200:  return speed_t(B19200)
        case 38400:  return speed_t(B38400)
        case 57600:  return speed_t(B57600)
        case 115200: return speed_t(B115200)
        default:
            throw SerialError.unsupportedBaudRate(baudRate)
        }
    }

    // MARK: Reading

    private func startReading(fd: Int32) {

        let source = DispatchSource.makeReadSource(
            fileDescriptor: fd,
            queue: readQueue
        )

        source.setEventHandler { [weak self] in

            var received = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)

            while true {

                let count = Darwin.read(
                    fd,
                    &buffer,
                    buffer.count
                )

                if count > 0 {
                    received.append(contentsOf: buffer[0..<count])
                    continue
                }

                if count == 0 {
                    break
                }

                if errno == EINTR {
                    continue
                }

                if errno == EAGAIN || errno == EWOULDBLOCK {
                    break
                }

                let errorCode = errno

                Task { @MainActor [weak self] in
                    self?.handleReadError(errorCode)
                }

                return
            }

            if !received.isEmpty {
                Task { @MainActor [weak self] in
                    self?.onReceive?(received)
                }
            }
        }

        source.setCancelHandler {
            Darwin.close(fd)
        }

        readSource = source
        source.resume()
    }

    private func handleReadError(_ errorCode: Int32) {

        lastError = String(cString: strerror(errorCode))
        disconnect()
    }

    // MARK: Writing

    /// Sends raw bytes to the serial port.
    func send(_ data: Data) throws {

        guard fileDescriptor >= 0 else {
            throw SerialError.notConnected
        }

        var offset = 0

        try data.withUnsafeBytes { rawBuffer in

            guard let baseAddress = rawBuffer.baseAddress else {
                return
            }

            while offset < data.count {

                let count = Darwin.write(
                    fileDescriptor,
                    baseAddress.advanced(by: offset),
                    data.count - offset
                )

                if count > 0 {
                    offset += count
                    continue
                }

                if count < 0 && errno == EINTR {
                    continue
                }

                throw SerialError.writeFailed(
                    String(cString: strerror(errno))
                )
            }
        }
    }

    /// Sends a UTF-8 string.
    func send(_ string: String) throws {
        try send(Data(string.utf8))
    }
}
