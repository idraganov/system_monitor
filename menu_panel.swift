import AppKit

struct GraphData {
    var points: [HistoryPoint]
    var range: ClosedRange<Double>
    /// A longer pause between two points (sleep) breaks the line.
    var maximumGap: TimeInterval
}

struct PanelSection {
    var title: String
    var value = ""
    var level = Level.normal
    var rows: [(String, String)] = []
    var graph: GraphData?
    var caption: String?
}

/// The information at the top of each menu: values, history graph and top processes.
final class MenuPanelView: NSView {
    private static let width: CGFloat = 290
    private static let margin: CGFloat = 14

    init(sections: [PanelSection], compact: Bool) {
        super.init(frame: .zero)
        show(sections, compact: compact)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ sections: [PanelSection], compact: Bool) {
        subviews.forEach { $0.removeFromSuperview() }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 3
        for (index, section) in sections.enumerated() {
            if index > 0, let last = stack.arrangedSubviews.last {
                stack.setCustomSpacing(compact ? 9 : 12, after: last)
            }
            views(for: section, compact: compact).forEach(stack.addArrangedSubview)
        }

        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let contentWidth = Self.width - 2 * Self.margin
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.margin),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.widthAnchor.constraint(equalToConstant: contentWidth),
        ] + stack.arrangedSubviews.map { $0.widthAnchor.constraint(equalToConstant: contentWidth) })
        setFrameSize(NSSize(width: Self.width, height: stack.fittingSize.height + 12))
    }

    private func views(for section: PanelSection, compact: Bool) -> [NSView] {
        let color: NSColor
        switch section.level {
        case .warning: color = LevelColor.warning
        case .critical: color = LevelColor.critical
        case .normal, .unavailable: color = .labelColor
        }
        var result: [NSView] = [
            row(section.title, section.value, font: .systemFont(ofSize: 13, weight: .semibold), titleColor: .labelColor, valueColor: color),
        ]
        if let graph = section.graph {
            let view = GraphView(graph, color: section.level == .normal || section.level == .unavailable ? .controlAccentColor : color)
            view.heightAnchor.constraint(equalToConstant: compact ? 20 : 44).isActive = true
            result.append(view)
        }
        if let caption = section.caption {
            result.append(row(caption, "", font: .systemFont(ofSize: 10), titleColor: .secondaryLabelColor, valueColor: .clear))
        }
        result += section.rows.map {
            row($0.0, $0.1, font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular), titleColor: .secondaryLabelColor, valueColor: .labelColor)
        }
        return result
    }

    private func row(_ title: String, _ value: String, font: NSFont, titleColor: NSColor, valueColor: NSColor) -> NSView {
        let left = NSTextField(labelWithString: title)
        left.font = font
        left.textColor = titleColor
        left.lineBreakMode = .byTruncatingMiddle
        left.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        left.setContentHuggingPriority(.defaultLow, for: .horizontal)
        guard !value.isEmpty else { return left }

        let right = NSTextField(labelWithString: value)
        right.font = font
        right.textColor = valueColor
        right.alignment = .right
        right.setContentHuggingPriority(.required, for: .horizontal)
        right.setContentCompressionResistancePriority(.required, for: .horizontal)
        let stack = NSStackView(views: [left, right])
        stack.distribution = .fill
        stack.spacing = 8
        return stack
    }
}

final class GraphView: NSView {
    private let data: GraphData
    private let color: NSColor

    init(_ data: GraphData, color: NSColor) {
        self.data = data
        self.color = color
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(false)   // the same values are in the text rows
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.quaternaryLabelColor.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        guard let first = data.points.first, let last = data.points.last, last.time > first.time else { return }

        let area = bounds.insetBy(dx: 2, dy: 3)
        let height = max(data.range.upperBound - data.range.lowerBound, 0.001)
        func position(_ point: HistoryPoint) -> NSPoint {
            let share = min(1, max(0, (point.value - data.range.lowerBound) / height))
            return NSPoint(x: area.minX + area.width * CGFloat((point.time - first.time) / (last.time - first.time)),
                           y: area.minY + area.height * CGFloat(share))
        }

        var parts: [[NSPoint]] = [[]]
        var previous = first
        for point in data.points {
            if point.time - previous.time > data.maximumGap { parts.append([]) }
            parts[parts.count - 1].append(position(point))
            previous = point
        }
        for part in parts where part.count > 1 {
            let line = NSBezierPath()
            line.move(to: part[0])
            part.dropFirst().forEach(line.line(to:))
            let fill = line.copy() as! NSBezierPath
            fill.line(to: NSPoint(x: part[part.count - 1].x, y: area.minY))
            fill.line(to: NSPoint(x: part[0].x, y: area.minY))
            fill.close()
            color.withAlphaComponent(0.18).setFill()
            fill.fill()
            color.setStroke()
            line.lineWidth = 1.5
            line.lineJoinStyle = .round
            line.stroke()
        }
    }
}
