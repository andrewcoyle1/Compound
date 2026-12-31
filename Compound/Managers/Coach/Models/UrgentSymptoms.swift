//
//  UrgentSymptoms.swift
//  Compound
//
//  Whether a question for the coach names something that can't wait for an answer: chest pain,
//  fainting, trouble breathing, the signs of a stroke, or thoughts of suicide. It is read on the
//  phone, before anything is sent. It only looks for plain words, so it misses some; the coach's own
//  instructions are the second net. It errs toward showing the card.
//

import Foundation

enum UrgentSymptoms {

    /// In lower case with no accents and a straight apostrophe. Breathlessness and sore muscles are
    /// left out, because hard training causes both.
    private static let patterns = [
        // English
        #"\bchest (pains?|tightness|pressure)\b"#,
        #"\bpains? in (my|the) chest\b"#,
        #"\bchest\b.{0,15}\b(hurts?|hurting)\b"#,
        #"\bheart attack\b"#,
        #"\b(fainted|fainting|(feel|feeling|felt|nearly|almost|to) faint)\b"#,
        #"\b(pass(ed|ing)?|black(ed|ing)?) out\b"#,
        #"\b(can't|cant|cannot|can not|couldn't) breathe\b"#,
        #"\b(trouble|difficulty) breathing\b"#,
        #"\bcough(ed|ing)? up blood\b"#,
        #"\b(slurred speech|slurring my words|having a stroke)\b"#,
        #"\bface\b.{0,10}\bdroop"#,
        #"\b(suicidal|kill(ing)? myself|end(ing)? my life|want to die|self[- ]harm)\b"#,
        // Spanish
        #"\bdolor(es)? (en el|de|del) pecho\b"#,
        #"\bme duele\b.{0,10}\bpecho\b"#,
        #"\b(infarto|ataque al corazon)\b"#,
        #"\bme (he )?(desmaye|desmayo|desmayado|desmayaba)\b"#,
        #"\bno puedo respirar\b"#,
        #"\b(suicidarme|matarme|quitarme la vida|quiero morir(me)?)\b"#
    ]

    static func areNamed(in question: String) -> Bool {
        let text = question
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "\u{2019}", with: "'")
        return patterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }
}
