import XCTest
@testable import PromptForge

final class ParserTests: XCTestCase {
    func testFullReply() {
        let raw = """
        <score_before>42</score_before>
        <diagnosis>
        - Vague task
        * No output format
        </diagnosis>
        <improved_prompt>
        <instructions>Summarize {{DOC}}.</instructions>
        </improved_prompt>
        <changes>
        1. Added XML tags
        2) Added a variable
        </changes>
        <questions>
        None
        </questions>
        <score_after>88/100</score_after>
        """
        let r = ForgeResult.parse(raw)
        XCTAssertEqual(r.scoreBefore, 42)
        XCTAssertEqual(r.scoreAfter, 88)
        XCTAssertEqual(r.diagnosis, ["Vague task", "No output format"])
        XCTAssertEqual(r.improvedPrompt, "<instructions>Summarize {{DOC}}.</instructions>")
        XCTAssertEqual(r.changes, ["Added XML tags", "Added a variable"])
        XCTAssertEqual(r.questions, [])
    }

    func testPartialStream() {
        let r = ForgeResult.parse("<score_before>30</score_before>\n<diagnosis>\n- x\n</diagnosis>\n<improved_prompt>\nHello wor</impr")
        XCTAssertEqual(r.scoreBefore, 30)
        XCTAssertEqual(r.improvedPrompt, "Hello wor")
        XCTAssertNil(r.scoreAfter)
    }

    func testPromptUserMessage() {
        let m = MetaPrompt.userMessage(draft: "write a poem", context: PromptContext(), target: .gpt, depth: .light, techniques: [.examples])
        XCTAssertTrue(m.contains("<draft_prompt>\nwrite a poem\n</draft_prompt>"))
        XCTAssertTrue(m.contains("Examples:"))
        XCTAssertFalse(m.contains("<context>"))
    }

    func testGoDeeperAsksForTheExpertVersionOfTheTask() {
        // The four parts of the "deeper, not bigger" move must all reach the model when the technique is on.
        let m = MetaPrompt.userMessage(draft: "summarize this paper", context: PromptContext(), target: .claude, depth: .standard, techniques: [.deeper])
        XCTAssertTrue(m.contains("- Go deeper: "))
        for part in ["deeper, not bigger", "top professional", "rawest material", "methods and tools", "other than the model and the author"] {
            XCTAssertTrue(Technique.deeper.instruction.contains(part), part)
        }
        // Off by default: auto mode never sends it.
        XCTAssertFalse(MetaPrompt.userMessage(draft: "x", context: PromptContext(), target: .claude, depth: .standard, techniques: []).contains("Go deeper"))
    }

    func testTransformAction() {
        let proof = AIAction.builtIns.first { $0.id == "proofread" }!
        let msg = ActionEngine.firstMessage(action: proof, text: "teh cat", options: PromptOptions())
        XCTAssertTrue(msg.content.contains("<text>\nteh cat\n</text>"))
        XCTAssertEqual(ActionEngine.system(for: proof), ActionEngine.transformSystem)
        XCTAssertEqual(ActionEngine.displayText(action: proof, raw: "  the cat\n"), "the cat")
    }

    func testFlowLayoutWraps() {
        let chip = CGSize(width: 40, height: 10)
        let r = FlowLayout.arrange([chip, chip, chip], width: 100, spacing: 5)
        XCTAssertEqual(r.origins, [CGPoint(x: 0, y: 0), CGPoint(x: 45, y: 0), CGPoint(x: 0, y: 15)])
        XCTAssertEqual(r.size, CGSize(width: 85, height: 25))
    }

    func testBuiltInIDsUnique() {
        XCTAssertEqual(Set(AIAction.builtIns.map(\.id)).count, AIAction.builtIns.count)
    }

    func testFlattenConversation() {
        XCTAssertEqual(CLIProvider.flatten([ChatMessage(role: "user", content: "hi")]), "hi")
        let f = CLIProvider.flatten([
            ChatMessage(role: "user", content: "a"),
            ChatMessage(role: "assistant", content: "b"),
            ChatMessage(role: "user", content: "c"),
        ])
        XCTAssertTrue(f.contains("<assistant>\nb\n</assistant>"))
        XCTAssertTrue(f.hasSuffix("c"))
    }

    func testSliderMathMapsPositionsAndClamps() {
        XCTAssertEqual(KitSlider.value(at: 50, width: 100, in: 0.5...2), 1.25)
        XCTAssertEqual(KitSlider.value(at: -10, width: 100, in: 0.5...2), 0.5)
        XCTAssertEqual(KitSlider.value(at: 200, width: 100, in: 0.5...2), 2)
        XCTAssertEqual(KitSlider.value(at: 10, width: 0, in: 0.5...2), 0.5)
        XCTAssertEqual(KitSlider.fraction(of: 1.25, in: 0.5...2), 0.5)
        XCTAssertEqual(KitSlider.fraction(of: 9, in: 0.5...2), 1)
        XCTAssertEqual(KitSlider.fraction(of: 1, in: 1...1), 0)
    }

    func testDictationAppendsTheTranscriptToTheDraft() {
        XCTAssertEqual(Dictation.merged("", "hello"), "hello")
        XCTAssertEqual(Dictation.merged("Write a poem", "about rain"), "Write a poem about rain")
        XCTAssertEqual(Dictation.merged("Line one\n", "line two"), "Line one\nline two")
        XCTAssertEqual(Dictation.merged("kept", ""), "kept")
    }
}
