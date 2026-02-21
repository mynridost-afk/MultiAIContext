//
//  DePersonalizer.swift
//  MultiAIContext
//
//  Created by Jay Upadhyay on 2/20/26.
//


import Foundation

struct DePersonalizer {
    static func maskPII(_ text: String) -> String {
        var masked = text
        
        // Simple email masking
        let emailPattern = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
        masked = masked.replacingOccurrences(of: emailPattern, with: "[EMAIL]", options: .regularExpression)
        
        // Simple name masking (example, replace capitalized words as placeholder)
        let namePattern = "\\b[A-Z][a-z]{1,}\\b"
        masked = masked.replacingOccurrences(of: namePattern, with: "[NAME]", options: .regularExpression)
        
        return masked
    }
}