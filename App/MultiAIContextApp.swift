//
//  MultiAIContextApp.swift
//  MultiAIContext
//
//  Created by Jay Upadhyay on 2/20/26.
//

import SwiftUI
import SwiftData

@main
struct MultiAIContextApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .modelContainer(for: [MemoryItem.self, ProjectItem.self])
        }
    }
}
