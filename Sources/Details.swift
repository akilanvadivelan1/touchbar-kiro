import Cocoa

/// What the hook knows about one Kiro session. Kiro's hooks report the project folder, the tool
/// being used and the timing, so that is what the details view shows. Empty means unknown, and
/// the details view hides it.
struct SessionDetails: Equatable {
    var host = ""             // the app running the session: "Kiro", "iTerm2", "Terminal"...
    var project = ""
    var branch = ""
    var tool = ""             // last tool Kiro used, in plain words
    var toolCalls = 0         // tool calls so far in the current (or last) turn
    var turnSeconds: Double?  // how long the current (or last) turn has taken
}

func compactCount(_ n: Int) -> String {
    n >= 1000 ? String(format: "%.1fk", Double(n) / 1000) : "\(n)"
}

enum DetailsRenderer {
    private static let labelFont = NSFont.systemFont(ofSize: 9, weight: .semibold)
    private static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)

    static func draw(_ c: CGContext, bounds: CGRect, details d: SessionDetails?) {
        var x = bounds.minX + 54
        guard let d, d != SessionDetails() else {
            text("No details for this session yet", NSFont.systemFont(ofSize: 12), .init(white: 1, alpha: 0.6),
                 at: NSPoint(x: x, y: bounds.midY - 8))
            return
        }
        var first = true
        func chip(_ label: String, _ value: String, maxWidth: CGFloat = .greatestFiniteMagnitude) {
            let room = min(maxWidth, bounds.maxX - 4 - x - (first ? 0 : 17))
            guard room > 24 else { return }
            if !first {
                c.setFillColor(CGColor(gray: 1, alpha: 0.15))
                c.fill(CGRect(x: x + 8, y: bounds.minY + 5, width: 1, height: bounds.height - 10))
                x += 17
            }
            first = false
            text(label, labelFont, NSColor(white: 1, alpha: 0.45), at: NSPoint(x: x, y: bounds.minY + 1), maxWidth: room)
            text(value, valueFont, .white, at: NSPoint(x: x, y: bounds.minY + 13), maxWidth: room)
            x += min(room, ceil(max(width(label, labelFont), width(value, valueFont))))
        }

        if !d.host.isEmpty { chip("RUNNING IN", d.host, maxWidth: 110) }
        if let s = d.turnSeconds { chip("THIS TURN", StatusModel.duration(s)) }
        if d.toolCalls > 0 { chip("TOOL CALLS", compactCount(d.toolCalls)) }
        if !d.tool.isEmpty { chip("LAST TOOL", d.tool, maxWidth: 150) }
        if !d.project.isEmpty { chip("PROJECT", d.project + (d.branch.isEmpty ? "" : " (\(d.branch))")) }
    }

    private static func width(_ s: String, _ f: NSFont) -> CGFloat {
        NSAttributedString(string: s, attributes: [.font: f]).size().width
    }

    private static func text(_ s: String, _ f: NSFont, _ col: NSColor, at p: NSPoint, maxWidth: CGFloat = .greatestFiniteMagnitude) {
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: col, .paragraphStyle: para])
        if maxWidth < .greatestFiniteMagnitude {
            a.draw(with: NSRect(x: p.x, y: p.y, width: maxWidth, height: f.pointSize + 5), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        } else {
            a.draw(at: p)
        }
    }
}
