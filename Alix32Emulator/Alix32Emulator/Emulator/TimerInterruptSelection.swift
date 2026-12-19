//
//  TimerInterruptSelection.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 19/12/2026.
//

import Foundation

enum TimerInterruptSelection: String, CaseIterable, Identifiable {
    case nmi
    case irq
    case firq

    var id: String { rawValue }
    var title: String { rawValue.uppercased() }

    var bridgeValue: USIMTimerInterruptType {
        switch self {
        case .nmi: return .NMI
        case .irq: return .IRQ
        case .firq: return .FIRQ
        }
    }
}

