//
//  VT100TerminalApp.swift
//  VT100Terminal
//
//  Created by Laurent Favard on 13/12/2026.
//

import SwiftUI

@main
struct VT100TerminalApp: App {
    @StateObject private var spyModel = SpyModel()

    var body: some Scene {
        WindowGroup {
            ContentView(spyModel: spyModel)
        }

        Window("Spy", id: "spy") {
            SpyWindow(spyModel: spyModel)
                .frame(minWidth: 760, minHeight: 420)
        }
    }
}
