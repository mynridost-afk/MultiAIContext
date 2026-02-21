//
//  MemoryItem.swift
//  MultiAIContext
//

import Foundation
import SwiftData

@Model
final class MemoryItem {
    @Attribute(.unique) var id: UUID
    var project: String
    var rawText: String
    var maskedText: String
    var aiModel: String
    var timestamp: Date
    
    init(project: String, rawText: String, maskedText: String, aiModel: String, timestamp: Date = Date()) {
        self.id = UUID()
        self.project = project
        self.rawText = rawText
        self.maskedText = maskedText
        self.aiModel = aiModel
        self.timestamp = timestamp
    }
}

