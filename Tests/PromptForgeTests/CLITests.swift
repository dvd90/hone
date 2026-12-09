import XCTest
@testable import PromptForge

final class CLITests: XCTestCase {
    private struct Scripted: LLMProvider {
        let reply: String
        let seen: @Sendable (String, [ChatMessage]) -> Void
        func stream(system: String, messages: [ChatMessage], maxTokens: Int) -> AsyncThrowingStream<String, Error> {
            seen(system, messages)
            return AsyncThrowingStream { c in
                // Two chunks: the command must join a streamed reply.
                let mid = reply.index(reply.startIndex, offsetBy: reply.count / 2)
                c.yield(String(reply[..<mid])); c.yield(String(reply[mid...])); c.finish()
            }
        }
    }

    func testParseReadsTargetAndNotes() throws {
        XCTAssertEqual(try CLI.parse([]), CLI.Request())
        XCTAssertEqual(try CLI.parse(["--target", "Coding agent", "--notes", "repo x"]),
                       CLI.Request(target: .codingAgent, notes: "repo x"))
        XCTAssertThrowsError(try CLI.parse(["--target", "nope"]))
        XCTAssertThrowsError(try CLI.parse(["--notes"]))
        XCTAssertThrowsError(try CLI.parse(["--other", "x"]))
    }

    func testParseReadsRepeatedTechniques() throws {
        XCTAssertEqual(try CLI.parse(["--technique", "Go deeper", "--technique", "Examples"]).techniques, [.deeper, .examples])
        XCTAssertThrowsError(try CLI.parse(["--technique", "nope"])) { error in
            XCTAssertTrue(error.localizedDescription.contains("Go deeper"))
        }
    }

    func testImproveSendsTheChosenTechniques() async throws {
        let sent = Box()
        let provider = Scripted(reply: "<improved_prompt>Deeper.</improved_prompt>") { system, messages in sent.set(system, messages) }
        _ = try await CLI.improve(draft: "x", request: .init(techniques: [.deeper]), provider: provider)
        XCTAssertTrue(try XCTUnwrap(sent.messages.first?.content).contains("- Go deeper: "))
    }

    func testImproveSendsTheDraftAndNotesAndParsesTheReply() async throws {
        let sent = Box()
        let provider = Scripted(reply: "<score_before>30</score_before><improved_prompt>Add a /health route.</improved_prompt><assumptions>\n- Express app\n</assumptions><score_after>85</score_after>") { system, messages in
            sent.set(system, messages)
        }
        let result = try await CLI.improve(draft: "add health", request: .init(target: .codingAgent, notes: "repo chassis"), provider: provider)
        XCTAssertEqual(result.improvedPrompt, "Add a /health route.")
        XCTAssertEqual(result.scoreBefore, 30)
        XCTAssertEqual(result.scoreAfter, 85)
        XCTAssertEqual(result.assumptions, ["Express app"])
        XCTAssertEqual(sent.system, MetaPrompt.system)
        let message = try XCTUnwrap(sent.messages.first?.content)
        XCTAssertTrue(message.contains("<draft_prompt>\nadd health\n</draft_prompt>"))
        XCTAssertTrue(message.contains("repo chassis"))
        // The result is what another tool reads: it must encode to JSON with these keys.
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(result)) as? [String: Any])
        XCTAssertEqual(json["improvedPrompt"] as? String, "Add a /health route.")
        XCTAssertEqual(json["scoreAfter"] as? Int, 85)
    }

    func testImproveFailsWhenTheReplyHasNoPrompt() async {
        let provider = Scripted(reply: "I cannot help with that.") { _, _ in }
        do {
            _ = try await CLI.improve(draft: "x", request: .init(), provider: provider)
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("no improved prompt"))
        }
    }
}

private final class Box: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var system = ""
    private(set) var messages: [ChatMessage] = []
    func set(_ s: String, _ m: [ChatMessage]) { lock.lock(); system = s; messages = m; lock.unlock() }
}
