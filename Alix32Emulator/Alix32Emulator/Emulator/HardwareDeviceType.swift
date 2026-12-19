//
//  HardwareDeviceType.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 19/12/2026.
//

import Foundation


enum HardwareDeviceType: Codable, Hashable {
    case ram
    case rom
    case mc6850
    case mc6821
    case unknown(String)

    var rawValue: String {
        switch self {
        case .ram:
            return "RAM"
        case .rom:
            return "ROM"
        case .mc6850:
            return "MC6850"
        case .mc6821:
            return "MC6821"
        case .unknown(let value):
            return value
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        switch value {
        case "RAM":
            self = .ram
        case "ROM":
            self = .rom
        case "MC6850":
            self = .mc6850
        case "MC6821":
            self = .mc6821
        default:
            self = .unknown(value)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

