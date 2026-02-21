//
//  APIKeys.swift
//  MultiAIContext
//
//  Created by Jay Upadhyay on 2/20/26.
//


import Foundation

struct APIKeys {
    static var openAI: String {
        guard let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path),
              let key = dict["OPENAI_API_KEY"] as? String else {
            fatalError("Missing OpenAI API key")
        }
        return key
    }

    static var anthropic: String {
        guard let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path),
              let key = dict["ANTHROPIC_API_KEY"] as? String else {
            fatalError("Missing Anthropic API key")
        }
        return key
    }
}