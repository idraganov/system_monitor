import AppKit
import SwiftUI

/// A number field that saves only when editing ends (Return, Tab, click elsewhere, window close),
/// so a half-typed number is never used. Values outside `range` move to the nearest limit.
struct NumberField: NSViewRepresentable {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String

    private static let formatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    static func string(_ value: Double) -> String {
        formatter.string(from: NSNumber(value: value)) ?? ""
    }

    /// Accepts the decimal separator of the current locale and also "." and ",".
    static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let number = Double(trimmed), number.isFinite else { return nil }
        return number
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: Self.string(value))
        field.alignment = .right
        field.bezelStyle = .roundedBezel
        field.delegate = context.coordinator
        field.setAccessibilityLabel(label)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.currentEditor() == nil {
            field.stringValue = Self.string(value)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NumberField
        init(_ parent: NumberField) { self.parent = parent }

        func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            if let number = NumberField.parse(field.stringValue) {
                let limited = min(parent.range.upperBound, max(parent.range.lowerBound, number))
                // Write only real changes: the field shows a rounded value.
                if NumberField.string(limited) != NumberField.string(parent.value) {
                    parent.value = limited
                }
            }
            field.stringValue = NumberField.string(parent.value)
        }
    }
}
