//
//  HardwareDeviceUsage.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 21/12/2026.
//

import Foundation

enum HardwareDeviceUsage: String, Codable {
    case undefined = "Undefined"
    case bootloader = "Bootloader"
    case terminal = "Terminal"
    case cartridge = "Cartridge"
}

