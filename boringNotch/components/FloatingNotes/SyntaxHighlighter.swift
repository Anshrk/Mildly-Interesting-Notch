//
//  SyntaxHighlighter.swift
//  boringNotch
//
//  A small, language-agnostic highlighter for fenced code blocks. It works
//  one line at a time (so multi-line comments and strings are not tracked)
//  and is meant to look reasonable, not to parse any language correctly.
//

import AppKit

enum SyntaxHighlighter {
    static func highlight(in storage: NSTextStorage, line: NSRange, text: NSString, language: String) {
        let code = text.substring(with: line)
        let whole = NSRange(location: 0, length: (code as NSString).length)

        // Later passes override earlier ones, so comments win over strings.
        paint(keywords, in: storage, code: code, whole: whole, line: line, color: .systemPink)
        paint(numbers, in: storage, code: code, whole: whole, line: line, color: .systemOrange)
        paint(strings, in: storage, code: code, whole: whole, line: line, color: .systemGreen)
        paint(commentRegex(for: language), in: storage, code: code, whole: whole, line: line, color: .systemGray)
    }

    private static func paint(
        _ regex: NSRegularExpression, in storage: NSTextStorage,
        code: String, whole: NSRange, line: NSRange, color: NSColor
    ) {
        for m in regex.matches(in: code, range: whole) {
            let range = NSRange(location: m.range.location + line.location, length: m.range.length)
            storage.addAttribute(.foregroundColor, value: color, range: range)
        }
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }

    private static let keywords = regex(
        #"\b(func|function|fn|def|let|var|const|val|if|else|elif|for|while|do|return|class|struct|enum|protocol|extension|interface|import|from|export|in|switch|case|default|break|continue|guard|self|this|super|true|false|nil|null|None|True|False|try|catch|except|finally|throw|throws|async|await|public|private|protected|static|final|new|then|end|and|or|not|is|as|with|yield|lambda|SELECT|FROM|WHERE|INSERT|UPDATE|DELETE|JOIN|ORDER|GROUP|BY|select|from|where|insert|update|delete|join)\b"#
    )
    private static let numbers = regex(#"\b\d+(\.\d+)?\b"#)
    private static let strings = regex(#""(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'"#)

    private static let slashComment = regex(#"//.*$"#)
    private static let hashComment = regex(#"#.*$"#)
    private static let dashComment = regex(#"--.*$"#)

    private static func commentRegex(for language: String) -> NSRegularExpression {
        switch language {
        case "python", "py", "sh", "bash", "zsh", "shell", "yaml", "yml", "ruby", "rb", "toml", "make", "makefile", "r":
            return hashComment
        case "sql", "lua", "haskell", "hs":
            return dashComment
        default:
            return slashComment
        }
    }
}
