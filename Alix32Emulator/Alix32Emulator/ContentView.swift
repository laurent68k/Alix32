//
//  ContentView.swift
//  Alix32Emulator
//
//  Created by Laurent Favard on 29/11/2026.
//

import SwiftUI
import SwiftTerm

struct ContentView: View {

    @State private var controller = EmulatorController()
    
    var body: some View {

        VStack(spacing: 0) {

            HStack {
                Text("Alix-32 Emulator")
                    .font(.headline)

                Spacer()

                Button("Reset") { controller.reset() }
                Button("Run") { controller.run() }
                Button("Pause") { controller.pause() }
            }
            .padding()

            Divider()

            AlixTerminalView(controller: controller)
                .frame(maxWidth: .infinity,
                       maxHeight: .infinity)
        }
        .frame(minWidth: 800, minHeight: 500)
    }
}

#Preview {
    ContentView()
}

/*
struct ContentView: View {
    var body: some View {
        VStack {
            Image(systemName: "globe")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Hello, world!")
        }
        .padding()
    }
}

#Preview {
    ContentView()
}*/
