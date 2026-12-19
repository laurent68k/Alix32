//
//  EFirmware.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 19/12/2026.
//

import Foundation

enum Firmware: String, CaseIterable, Identifiable {
    case alix32Mon = "Alix32Mon"
    case cocoBasic = "CocoBasic"
    case sbc6809GMon = "EKMonitorGMon"
    case ek6809Monitor = "EK6809Monitor"
    
    var id: String { rawValue }
}
