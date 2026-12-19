import Foundation

enum MC6821Port {
    case a
    case b
}

struct MC6821State: Identifiable {
    let address: UInt16
    var portADirection: UInt8
    var portAInput: UInt8
    var portAOutput: UInt8
    var portBDirection: UInt8
    var portBInput: UInt8
    var portBOutput: UInt8

    var id: UInt16 { address }
}
