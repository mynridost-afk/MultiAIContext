import SwiftUI
import SwiftData

// MARK: - Chat Message
struct ChatMessage: Identifiable, Hashable {
    let id = UUID()
    let text: String
    let model: AIModel
    let isUser: Bool
}

// MARK: - Content View
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \MemoryItem.timestamp, order: .forward) private var allMemoryItems: [MemoryItem]
    
    @State private var selectedProject: String = "Default"
    @State private var newProjectName: String = ""
    @State private var showingProjectAlert = false
    @State private var showingMemoryBank = false
    
    @State private var inputText: String = ""
    @State private var messages: [ChatMessage] = []
    @State private var sessionMessages: [AIModel: [ChatMessage]] = [:]
    @State private var selectedModel: AIModel = .openAI
    
    @State private var messagesSent = 0
    @State private var showLimitAlert = false
    private let maxMessagesPerSession = 20
    private let aiClient = AIClient()

    // FIXED: Move logic out of the body to prevent "Ambiguous" compiler errors
    var projectList: [String] {
        let savedNames = allMemoryItems.map { $0.project }
        var uniqueNames = Array(Set(savedNames)).sorted()
        if !uniqueNames.contains("Default") {
            uniqueNames.insert("Default", at: 0)
        }
        return uniqueNames
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // MARK: - Project Header
                HStack {
                    Menu {
                        ForEach(projectList, id: \.self) { proj in
                            Button(proj) {
                                selectedProject = proj
                                loadMessages(for: selectedModel)
                            }
                        }
                        
                        Divider()
                        
                        Button(action: { showingProjectAlert = true }) {
                            Label("New Project", systemImage: "plus")
                        }
                    } label: {
                        HStack {
                            Text("Project: **\(selectedProject)**")
                            Image(systemName: "chevron.down").font(.caption)
                        }
                    }
                    
                    Spacer()
                    
                    Button(role: .destructive, action: clearCurrentProject) {
                        Image(systemName: "trash")
                    }
                }
                .padding()
                .background(Color(.secondarySystemBackground))

                Picker("Model", selection: $selectedModel) {
                    Text("OpenAI").tag(AIModel.openAI)
                    Text("Anthropic").tag(AIModel.anthropic)
                }
                .pickerStyle(.segmented)
                .padding()
                .onChange(of: selectedModel) { loadMessages(for: selectedModel) }
                .onChange(of: selectedProject) { loadMessages(for: selectedModel) }

                // MARK: - Chat Scroll
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            if messages.isEmpty {
                                Text("No messages in this context.")
                                    .foregroundColor(.gray)
                                    .padding(.top, 40)
                            }
                            ForEach(messages) { msg in
                                MessageBubble(message: msg)
                                    .id(msg.id)
                            }
                        }
                        .padding()
                    }
                }

                // MARK: - Input Area
                HStack {
                    TextField("Message...", text: $inputText)
                        .textFieldStyle(.roundedBorder)
                    Button("Send", action: sendMessage)
                        .buttonStyle(.borderedProminent)
                }
                .padding()
            }
            .navigationTitle("Multi-AI Context")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Memories") { showingMemoryBank = true }
                }
            }
            .sheet(isPresented: $showingMemoryBank) {
                MemoryBankView(currentProject: selectedProject)
            }
            .alert("New Project", isPresented: $showingProjectAlert) {
                TextField("Name", text: $newProjectName)
                Button("Create") {
                    if !newProjectName.isEmpty {
                        let name = newProjectName
                        selectedProject = name
                        messages = []
                        newProjectName = ""
                        
                        let marker = MemoryItem(
                            project: name,
                            rawText: "Project Created",
                            maskedText: "",
                            aiModel: "system"
                        )
                        context.insert(marker)
                        try? context.save()
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - Helpers
    private func clearCurrentProject() {
        messages = []
        let toDelete = allMemoryItems.filter { $0.project == selectedProject }
        for item in toDelete { context.delete(item) }
        try? context.save()
    }

    private func loadMessages(for model: AIModel) {
        messages = allMemoryItems
            .filter { $0.project == selectedProject && $0.aiModel == model.rawValue }
            .map { ChatMessage(text: $0.rawText, model: model, isUser: true) }
    }

    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let currentInput = inputText
        let currentModel = selectedModel
        let userMessage = ChatMessage(text: currentInput, model: currentModel, isUser: true)
        
        messages.append(userMessage)
        inputText = ""

        aiClient.sendMessage(to: currentModel, message: currentInput, history: messages) { responseText in
            DispatchQueue.main.async {
                let aiMessage = ChatMessage(text: responseText, model: currentModel, isUser: false)
                messages.append(aiMessage)

                let memory = MemoryItem(
                    project: selectedProject,
                    rawText: currentInput,
                    maskedText: currentInput,
                    aiModel: currentModel.rawValue
                )
                context.insert(memory)
                try? context.save()
            }
        }
    }
}

// MARK: - Message Bubble
struct MessageBubble: View {
    let message: ChatMessage
    var body: some View {
        HStack {
            if message.isUser { Spacer() }
            Text(message.text)
                .padding()
                .foregroundColor(.white)
                .background(message.isUser ? Color.blue : Color.green)
                .cornerRadius(12)
            if !message.isUser { Spacer() }
        }
    }
}

// MARK: - AIModel RawRepresentable Fix
extension AIModel: RawRepresentable, Hashable {
    public typealias RawValue = String
    public init?(rawValue: String) {
        switch rawValue.lowercased() {
        case "openai": self = .openAI
        case "anthropic": self = .anthropic
        default: return nil
        }
    }
    public var rawValue: String {
        switch self {
        case .openAI: return "openai"
        case .anthropic: return "anthropic"
        }
    }
}
