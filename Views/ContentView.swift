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
    @Query(sort: \ProjectItem.timestamp, order: .reverse) private var allProjects: [ProjectItem]
    
    @State private var selectedProject: String = "Default"
    // in-session set of newly created project names so they appear immediately
    @State private var createdProjects: Set<String> = []
    @State private var newProjectName: String = ""
    @State private var showingProjectAlert = false
    @State private var showingMemoryBank = false
    
    @State private var inputText: String = ""
    @State private var messages: [ChatMessage] = []
    // CHANGED: sessionMessages is now keyed by project -> model -> messages
    @State private var sessionMessages: [String: [AIModel: [ChatMessage]]] = [:]
    @State private var selectedModel: AIModel = .openAI
    // Track previous selections so we can save under the old keys before state changes
    @State private var prevSelectedModel: AIModel = .openAI
    @State private var prevSelectedProject: String = "Default"
    
    @State private var messagesSent = 0
    @State private var showLimitAlert = false
    private let maxMessagesPerSession = 20
    private let aiClient = AIClient()

    // FIXED: Move logic out of the body to prevent "Ambiguous" compiler errors
    var projectList: [String] {
        // Merge created projects (session-only) with persisted ProjectItems
        var set = Set(allProjects.map { $0.name })
        set.formUnion(createdProjects)
        var names = Array(set).sorted()
        if names.isEmpty {
            names = Array(Set(allMemoryItems.map { $0.project })).sorted()
        }
        // Ensure Default is first
        if !names.contains("Default") {
            names.insert("Default", at: 0)
        } else {
            names.removeAll { $0 == "Default" }
            names.insert("Default", at: 0)
        }
        return names
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // MARK: - Project Header
                HStack {
                    Menu {
                        ForEach(projectList, id: \.self) { proj in
                            Button(proj) {
                                // Save current session messages for the project/model that are active now
                                // Use the current selectedModel here because the Menu action runs before any model change
                                saveCurrentSession(forProject: selectedProject, model: selectedModel)
                                // switch to the target project
                                prevSelectedProject = proj
                                selectedProject = proj
                                // load for the current model under the newly selected project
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
                .onChange(of: selectedModel) { newModel in
                    // Save the current messages under the previous model key for the same project
                    saveCurrentSession(forProject: selectedProject, model: prevSelectedModel)
                    // Load messages for the newly selected model
                    loadMessages(for: newModel)
                    // Update previous model tracker
                    prevSelectedModel = newModel
                }
                .onChange(of: selectedProject) { newProject in
                    // Save the current messages under the previous project/model
                    saveCurrentSession(forProject: prevSelectedProject, model: prevSelectedModel)
                    // Load messages for the current model in the new project
                    loadMessages(for: selectedModel)
                    // Update previous project tracker
                    prevSelectedProject = newProject
                }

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
                    let trimmed = newProjectName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    // If it already exists in persisted list, just select it
                    if allProjects.contains(where: { $0.name == trimmed }) {
                        selectedProject = trimmed
                        prevSelectedProject = trimmed
                        newProjectName = ""
                        loadMessages(for: selectedModel)
                        return
                    }
                    
                    // Save session for current project/model before switching
                    saveCurrentSession(forProject: selectedProject, model: selectedModel)

                    // Optimistically record the created project in-session and update UI immediately
                    createdProjects.insert(trimmed)
                    let previousSelection = selectedProject
                    selectedProject = trimmed
                    prevSelectedProject = trimmed
                    messages = []
                    newProjectName = ""
                    sessionMessages[trimmed] = [:]

                    // Now persist the ProjectItem and a MemoryItem marker
                    let projectItem = ProjectItem(name: trimmed)
                    context.insert(projectItem)
                    let marker = MemoryItem(
                        project: trimmed,
                        rawText: "Project Created",
                        maskedText: "",
                        aiModel: "system"
                    )
                    context.insert(marker)

                    do {
                        try context.save()
                        // persisted ok; reload messages if necessary
                        // Remove from createdProjects if it has become persisted (keeps set small)
                        if allProjects.contains(where: { $0.name == trimmed }) {
                            createdProjects.remove(trimmed)
                        }
                        loadMessages(for: selectedModel)
                    } catch {
                        // Roll back optimistic changes on failure
                        print("Error saving new project: \(error)")
                        // remove from createdProjects and restore selection
                        createdProjects.remove(trimmed)
                        selectedProject = previousSelection
                        prevSelectedProject = previousSelection
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .onAppear {
            prevSelectedModel = selectedModel
            prevSelectedProject = selectedProject
            // Keep createdProjects in-session empty on appear; Query `allProjects` drives persisted list
            createdProjects = []
            loadMessages(for: selectedModel)
        }
        .onChange(of: allProjects) { _ in
            // No-op: Query updates will be picked up in projectList automatically
        }
     }

    // MARK: - Helpers
    private func saveCurrentSession(forProject project: String, model: AIModel) {
        // Persist only the messages that belong to the specified model to avoid cross-model leakage
        let filtered = messages.filter { $0.model == model }
        var projDict = sessionMessages[project] ?? [:]
        projDict[model] = filtered
        sessionMessages[project] = projDict
    }

    private func clearCurrentProject() {
        messages = []
        // Delete MemoryItems belonging to project
        let toDelete = allMemoryItems.filter { $0.project == selectedProject }
        for item in toDelete { context.delete(item) }
        // Also delete the ProjectItem records
        let projectRecords = allProjects.filter { $0.name == selectedProject }
        for p in projectRecords { context.delete(p) }
        do {
            try context.save()
        } catch {
            print("Error deleting project data: \(error)")
        }
        // Clear in-memory session data for the project
        sessionMessages[selectedProject] = nil
        // Remove from createdProjects if present
        createdProjects.remove(selectedProject)
     }

    private func loadMessages(for model: AIModel) {
        // If we have session messages in-memory for this project+model, use them
        if let projDict = sessionMessages[selectedProject], let cached = projDict[model], !cached.isEmpty {
            messages = cached
            return
        }

        // Otherwise, reconstruct from persisted MemoryItem for this project and model
        let persisted = allMemoryItems
            .filter { $0.project == selectedProject && $0.aiModel.lowercased() == model.rawValue }
            .sorted(by: { $0.timestamp < $1.timestamp })

        var reconstructed: [ChatMessage] = []
        // Since MemoryItem doesn't store explicit role, we'll reconstruct by alternating entries
        var expectingUser = true
        for item in persisted {
            let isUser = item.rawText != "" && expectingUser
            let msg = ChatMessage(text: item.rawText, model: model, isUser: isUser)
            reconstructed.append(msg)
            expectingUser.toggle()
        }

        messages = reconstructed
        // Cache into session under current project (ensure only model's messages are stored)
        var projDict = sessionMessages[selectedProject] ?? [:]
        projDict[model] = messages.filter { $0.model == model }
        sessionMessages[selectedProject] = projDict
    }

    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let currentInput = inputText
        let currentModel = selectedModel
        let currentProject = selectedProject
        let userMessage = ChatMessage(text: currentInput, model: currentModel, isUser: true)
        
        messages.append(userMessage)
        // update session cache immediately
        var projDict = sessionMessages[currentProject] ?? [:]
        projDict[currentModel] = messages.filter { $0.model == currentModel }
        sessionMessages[currentProject] = projDict
        inputText = ""

        // Persist user message
        let userMemory = MemoryItem(
            project: currentProject,
            rawText: currentInput,
            maskedText: currentInput,
            aiModel: currentModel.rawValue
        )
        context.insert(userMemory)
        try? context.save()

        aiClient.sendMessage(to: currentModel, message: currentInput, history: messages) { responseText in
            DispatchQueue.main.async {
                let aiMessage = ChatMessage(text: responseText, model: currentModel, isUser: false)
                self.messages.append(aiMessage)
                // update session cache after AI response
                var projDict = self.sessionMessages[currentProject] ?? [:]
                projDict[currentModel] = self.messages.filter { $0.model == currentModel }
                self.sessionMessages[currentProject] = projDict

                // Persist AI response as a MemoryItem as well
                let aiMemory = MemoryItem(
                    project: currentProject,
                    rawText: responseText,
                    maskedText: responseText,
                    aiModel: currentModel.rawValue
                 )
                 context.insert(aiMemory)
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
