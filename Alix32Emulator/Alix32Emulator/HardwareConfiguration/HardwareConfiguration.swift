import Foundation

struct HardwareDeviceConfiguration: Codable {
    let type: HardwareDeviceType
    let address: String
    let size: UInt32?

    var addressValue: UInt32? {
        guard address.hasPrefix("0x") else { return nil }
        return UInt32(address.dropFirst(2), radix: 16)
    }

    var bridgeValue: [String: Any]? {
        guard !isUnknown else { return nil }
        var value: [String: Any] = [
            "type": type.rawValue,
            "address": NSNumber(value: addressValue ?? 0)
        ]
        if let size {
            value["size"] = NSNumber(value: size)
        }
        return value
    }

    var isUnknown: Bool {
        if case .unknown = type {
            return true
        }
        return false
    }
}

struct HardwareConfiguration: Codable, Identifiable {
    let name: String
    let devices: [HardwareDeviceConfiguration]

    var id: String { name }

    var firmwareROM: HardwareDeviceConfiguration? {
        devices.first { $0.type == .rom }
    }

    func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !devices.isEmpty else {
            throw HardwareConfigurationError.invalidProfile(name)
        }

        var ranges: [(start: UInt32, end: UInt32)] = []
        var deviceTypes = Set<HardwareDeviceType>()

        for device in devices {
            if device.isUnknown {
                continue
            }
            let allowsMultipleDevices = device.type == .mc6821
            guard let address = device.addressValue, address <= 0xFFFF,
                  allowsMultipleDevices || deviceTypes.insert(device.type).inserted else {
                throw HardwareConfigurationError.invalidDevice(name, device.type.rawValue)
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

        guard firmwareROM != nil else {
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

enum HardwareConfigurationError: LocalizedError {
    case missingFile
    case noProfiles
    case invalidProfile(String)
    case invalidDevice(String, String)
    case overlappingDevices(String)
    case missingROM(String)
    case duplicateName(String)

    var errorDescription: String? {
        switch self {
        case .missingFile:
            return "Le fichier Hardware.json est introuvable dans l’application."
        case .noProfiles:
            return "Aucune configuration matérielle n’est définie."
        case .invalidProfile(let name):
            return "La configuration « \(name) » est vide ou ne possède pas de nom."
        case .invalidDevice(let profile, let type):
            return "Le composant \(type) de « \(profile) » a une adresse ou une taille invalide."
        case .overlappingDevices(let profile):
            return "Les plages mémoire de « \(profile) » se chevauchent."
        case .missingROM(let profile):
            return "La configuration « \(profile) » ne définit aucune ROM pour le firmware."
        case .duplicateName(let name):
            return "Le nom de configuration « \(name) » est utilisé plusieurs fois."
        }
    }
}
