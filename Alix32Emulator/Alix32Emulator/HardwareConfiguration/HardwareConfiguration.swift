//
//  HardwareDeviceConfiguration.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 21/12/2026.
//


import Foundation

struct HardwareConfiguration: Codable, Identifiable {
    let name: String
    let devices: [HardwareDeviceConfiguration]

    var id: String { name }

    var firmwareROMs: [HardwareDeviceConfiguration] {
        let bootloaderROMs = devices.filter {
            $0.type == .rom && $0.effectiveUsage == .bootloader
        }
        if !bootloaderROMs.isEmpty {
            return bootloaderROMs
        }
        return Array(devices.filter {
            $0.type == .rom && $0.effectiveUsage == .undefined
        }.prefix(1))
    }

    var terminalDevice: HardwareDeviceConfiguration? {
        devices.first {
            $0.type == .mc6850 && $0.effectiveUsage == .terminal
        }
    }

    func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !devices.isEmpty else {
            throw HardwareConfigurationError.invalidProfile(name)
        }

        var ranges: [(start: UInt32, end: UInt32)] = []
        for device in devices {
            if device.isUnknown {
                continue
            }
            guard !device.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let address = device.addressValue, address <= 0xFFFF else {
                throw HardwareConfigurationError.invalidDevice(name, device.type.rawValue)
            }

            if device.type == .rom || device.type == .mc6850 {
                guard device.usage != nil else {
                    throw HardwareConfigurationError.missingUsage(
                        name,
                        device.name,
                        device.type.rawValue
                    )
                }
            }

            switch (device.effectiveUsage, device.type) {
            case (.undefined, _), (.bootloader, .rom), (.cartridge, .rom), (.terminal, .mc6850):
                break
            default:
                throw HardwareConfigurationError.invalidUsage(
                    name,
                    device.name,
                    device.effectiveUsage.rawValue
                )
            }

            let size: UInt32
            switch device.type {
            case .ram, .rom:
                guard let configuredSize = device.size,
                      configuredSize > 0,
                      configuredSize <= 0x10000,
                      configuredSize.nonzeroBitCount == 1,
                      address % configuredSize == 0,
                      address + configuredSize <= 0x10000 else {
                    throw HardwareConfigurationError.invalidDevice(name, device.type.rawValue)
                }
                size = configuredSize
            case .mc6850:
                guard device.size == nil, address & 1 == 0,
                      address + 2 <= 0x10000 else {
                    throw HardwareConfigurationError.invalidDevice(name, device.type.rawValue)
                }
                size = 2
            case .mc6821:
                guard device.size == nil, address & 3 == 0,
                      address + 4 <= 0x10000 else {
                    throw HardwareConfigurationError.invalidDevice(name, device.type.rawValue)
                }
                size = 4
            case .unknown:
                continue
            }

            let end = address + size
            guard !ranges.contains(where: { address < $0.end && $0.start < end }) else {
                throw HardwareConfigurationError.overlappingDevices(name)
            }
            ranges.append((address, end))
        }

        let terminalDevices = devices.filter {
            $0.type == .mc6850 && $0.effectiveUsage == .terminal
        }
        guard terminalDevices.count <= 1 else {
            throw HardwareConfigurationError.multipleTerminalDevices(name)
        }

        let bootloaderROMs = devices.filter {
            $0.type == .rom && $0.effectiveUsage == .bootloader
        }
        guard bootloaderROMs.count <= 1 else {
            throw HardwareConfigurationError.multipleBootloaderROMs(name)
        }

        guard !firmwareROMs.isEmpty else {
            throw HardwareConfigurationError.missingROM(name)
        }
    }

    static func loadBundled() throws -> [HardwareConfiguration] {
        guard let url = Bundle.main.url(forResource: "Hardware", withExtension: "json") else {
            throw HardwareConfigurationError.missingFile
        }

        let configurations = try JSONDecoder().decode(
            [HardwareConfiguration].self,
            from: Data(contentsOf: url)
        )
        guard !configurations.isEmpty else {
            throw HardwareConfigurationError.noProfiles
        }

        var names = Set<String>()
        for configuration in configurations {
            try configuration.validate()
            guard names.insert(configuration.name).inserted else {
                throw HardwareConfigurationError.duplicateName(configuration.name)
            }
        }
        return configurations
    }
}

struct HardwareComponentWindowTarget: Codable, Hashable {
    let name: String
    let address: UInt16
}

enum HardwareConfigurationError: LocalizedError {
    case missingFile
    case noProfiles
    case invalidProfile(String)
    case invalidDevice(String, String)
    case missingUsage(String, String, String)
    case invalidUsage(String, String, String)
    case overlappingDevices(String)
    case missingROM(String)
    case multipleBootloaderROMs(String)
    case multipleTerminalDevices(String)
    case duplicateName(String)

    var errorDescription: String? {
        switch self {
        case .missingFile:
            return "The Hardware.json file could not be found in the app."
        case .noProfiles:
            return "No hardware configurations are defined."
        case .invalidProfile(let name):
            return "The “\(name)” configuration is empty or has no name."
        case .invalidDevice(let profile, let type):
            return "The \(type) component in “\(profile)” has an invalid address or size."
        case .missingUsage(let profile, let device, let type):
            return "The \(type) component “\(device)” in “\(profile)” must declare a usage."
        case .invalidUsage(let profile, let device, let usage):
            return "Usage “\(usage)” is invalid for “\(device)” in “\(profile)”."
        case .overlappingDevices(let profile):
            return "Memory ranges overlap in “\(profile)”."
        case .missingROM(let profile):
            return "The “\(profile)” configuration has no Bootloader or Undefined ROM for firmware."
        case .multipleBootloaderROMs(let profile):
            return "The “\(profile)” configuration has more than one Bootloader ROM."
        case .multipleTerminalDevices(let profile):
            return "The “\(profile)” configuration has more than one MC6850 assigned to the terminal."
        case .duplicateName(let name):
            return "The hardware configuration name “\(name)” is used more than once."
        }
    }
}
