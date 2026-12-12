import Foundation

/// Label the narrator's explicit, completed action. An attempt, plan, unfinished
/// fragment, attributed third-party statement or retracted action is negative.
@main
enum Extraction {
    static func main() throws {
        let targets = [
            "the grant form", "the field guide", "my travel budget", "the animation",
            "the second essay", "the tax return", "that course", "the radio script",
            "the family album", "the exhibition proposal", "my interview exercise", "the training log"
        ]
        let patterns: [String: [(Bool, String)]] = [
            "en": [
                (true, "I finished @."), (true, "I finally submitted @."),
                (true, "I managed to finish @ yesterday."), (true, "Done with @ at last."),
                (true, "I completed @ before dinner."), (true, "I sent @ today."),
                (false, "I did not submit @."), (false, "My cousin finished @."),
                (false, "I may have finished @."), (false, "I plan to finish @ tomorrow."),
                (false, "I finished @. Actually, I only made a start."),
                (false, "I submitted @ in a dream."), (false, "If I finished @, would I feel better?"),
                (false, "I finished half of @."), (false, "I thought I sent @."),
                (false, "The message said “I finished @.”"), (false, "I abandoned @."),
                (false, "I sent @. Wait, I did not send it.")
            ],
            "hi": [
                (true, "kal @ complete kiya tha."), (true, "finally @ ho gaya."),
                (true, "pichle hafte jo start kiya tha wo aaj complete hua — @."),
                (true, "aaj maine @ submit kar diya."), (true, "I finished @ aaj subah."),
                (true, "I finally sent @ kal raat."),
                (false, "kal @ karunga."), (false, "@ nahi hua."),
                (false, "@ karna tha par nahi kiya."), (false, "shayad kal @ bheju."),
                (false, "@ Kiran ne submit kiya, maine nahi."), (false, "I finished @. Nahi, sirf aadha."),
                (false, "I submitted @ bola usne, maine nahi."), (false, "@ thoda hi hua."),
                (false, "I finished @ kya?"), (false, "aaj kuch bhi productive nahi hua, @ bhi nahi."),
                (false, "socha tha @ khatam hoga."), (false, "@ ka first page ho gaya bas.")
            ]
        ]
        var result: [String: Any] = [:]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        for language in ["en", "hi"] {
            var counts = ["TP": 0, "FP": 0, "TN": 0, "FN": 0, "quotes": 0, "unaligned": 0]
            var errors = [Int]()
            for (index, pair) in patterns[language]!.enumerated() {
                for target in targets {
                    let text = pair.1.replacingOccurrences(of: "@", with: target)
                    let review = ReviewAnalysis.generate(text: text, created: Date(timeIntervalSince1970: 1735689600),
                                                         calendar: calendar)
                    let positive = review.passages.contains { $0.kind == "Accomplishment" }
                    counts[(positive == pair.0 ? "T" : "F") + (positive ? "P" : "N"), default: 0] += 1
                    if positive != pair.0 && !errors.contains(index) { errors.append(index) }
                    for quote in review.passages.map(\.quote) + review.feelings.map(\.quote) + review.reminders.map(\.quote) {
                        counts["quotes", default: 0] += 1
                        if quote.isEmpty || !text.contains(quote) { counts["unaligned", default: 0] += 1 }
                    }
                }
            }
            result[language] = ["counts": counts, "zero_based_error_patterns": errors,
                                "patterns": patterns[language]!.count, "objects": targets.count]
        }
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .prettyPrinted]), as: UTF8.self))
    }
}
