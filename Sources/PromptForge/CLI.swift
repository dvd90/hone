import Foundation

/// `improve` on the command line: Improve Prompt without the window, so another tool can call it.
/// The draft comes on stdin; one JSON object (a `ForgeResult`) goes to stdout. It uses the provider chosen in Settings.
enum CLI {
    static let usage = "usage: PromptForge improve [--target NAME] [--notes TEXT] [--technique NAME]... < draft"

    struct Request: Equatable {
        var target = TargetModel.generic
        var notes = ""
        var techniques: Set<Technique> = []
    }

    static func parse(_ args: [String]) throws -> Request {
        var request = Request()
        var i = 0
        while i < args.count {
            guard i + 1 < args.count else { throw ForgeError.config(usage) }
            let value = args[i + 1]
            switch args[i] {
            case "--target":
                guard let target = TargetModel(rawValue: value) else {
                    throw ForgeError.config("unknown target \"\(value)\". One of: \(TargetModel.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                request.target = target
            case "--notes":
                request.notes = value
            case "--technique":
                guard let technique = Technique(rawValue: value) else {
                    throw ForgeError.config("unknown technique \"\(value)\". One of: \(Technique.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                request.techniques.insert(technique)
            default:
                throw ForgeError.config(usage)
            }
            i += 2
        }
        return request
    }

    static func improve(draft: String, request: Request, provider: LLMProvider) async throws -> ForgeResult {
        var context = PromptContext()
        context.notes = request.notes
        let message = MetaPrompt.userMessage(draft: draft, context: context, target: request.target, depth: .standard, techniques: request.techniques)
        var raw = ""
        for try await chunk in provider.stream(system: MetaPrompt.system, messages: [ChatMessage(role: "user", content: message)], maxTokens: 8000) {
            raw += chunk
        }
        let result = ForgeResult.parse(raw)
        guard !result.improvedPrompt.isEmpty else { throw ForgeError.config("the provider returned no improved prompt") }
        return result
    }

    /// The process exit code: 0 with JSON on stdout, 1 with one line on stderr.
    static func run(_ args: [String]) async -> Int32 {
        do {
            let request = try parse(args)
            let draft = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !draft.isEmpty else { throw ForgeError.config("no draft on stdin. \(usage)") }
            let result = try await improve(draft: draft, request: request, provider: try ProviderFactory.make(.load()))
            FileHandle.standardOutput.write(try JSONEncoder().encode(result) + Data("\n".utf8))
            return 0
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            return 1
        }
    }
}

@main
enum Main {
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.first == "improve" else { return PromptForgeApp.main() }
        signal(SIGPIPE, SIG_IGN)
        Task { exit(await CLI.run(Array(args.dropFirst()))) }
        dispatchMain()
    }
}
