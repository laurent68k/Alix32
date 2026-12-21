//
//  HardwareDeviceConfiguration.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 21/12/2026.
//

import Foundation

struct HardwareDeviceConfiguration: Codable {
    let name: String
    let type: HardwareDeviceType
    let address: String
    let size: UInt32?
    let usage: HardwareDeviceUsage?

    var effectiveUsage: HardwareDeviceUsage {
        usage ?? .undefined
    }

    var id: String {
        "\(type.rawValue)-\(address)"
    }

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
