import SwiftUI
import UIKit

/// A short text to ask for, such as a list's name.
struct TextPrompt: Identifiable {
    let id = UUID()
    /// What to type, shown in the empty field.
    let placeholder: String
    /// What the field starts with, for changing a name.
    var text = ""
    let onDone: (String) -> Void
    /// Runs when the keyboard has gone, whether or not it was answered. Focus
    /// can move from here on, and not before: see `Coordinator.focusReturned`.
    var onClosed: () -> Void = {}
}

extension View {
    /// Asks for `prompt` on the system's keyboard screen.
    ///
    /// The keyboard opens straight from the button that asks, and its Done key
    /// answers. The alert with a text field that this replaces needed the field
    /// selected first, and then a second trip to its Create button: nine presses
    /// of the remote besides the letters. Back closes the keyboard and changes
    /// nothing.
    func textPrompt(_ prompt: Binding<TextPrompt?>) -> some View {
        background(TextPromptField(prompt: prompt).frame(width: 1, height: 1))
    }
}

/// A text field nobody sees. On tvOS a field shows the keyboard screen when it
/// starts editing, which code can ask for as well as a click.
private struct TextPromptField: UIViewRepresentable {
    @Binding var prompt: TextPrompt?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.returnKeyType = .done
        field.autocapitalizationType = .words
        // Clear rather than hidden: a hidden field cannot start editing.
        field.alpha = 0.01
        field.isAccessibilityElement = false
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        let coordinator = context.coordinator
        coordinator.close = { self.prompt = nil }
        guard let prompt, coordinator.current?.id != prompt.id else { return }
        coordinator.current = prompt
        field.placeholder = prompt.placeholder
        field.text = prompt.text
        // The keyboard is a screen of its own, and cannot be presented in the
        // middle of an update.
        DispatchQueue.main.async { field.becomeFirstResponder() }
    }

    /// Skipped by the focus engine, so nothing on the page can move into it.
    final class Field: UITextField {
        override var canBecomeFocused: Bool { false }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var current: TextPrompt?
        var close: () -> Void = {}
        private var onClosed: (() -> Void)?

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }

        func textFieldDidEndEditing(_ field: UITextField, reason: UITextField.DidEndEditingReason) {
            guard let answered = current else { return }
            current = nil
            close()
            onClosed = answered.onClosed
            NotificationCenter.default.addObserver(self, selector: #selector(focusReturned),
                                                   name: UIFocusSystem.didUpdateNotification, object: nil)
            if reason == .committed { answered.onDone(field.text ?? "") }
        }

        /// The keyboard takes a moment to go, and tvOS then hands focus back to
        /// the button that asked. Moving focus any sooner is undone by that.
        @objc private func focusReturned() {
            NotificationCenter.default.removeObserver(self, name: UIFocusSystem.didUpdateNotification, object: nil)
            let action = onClosed
            onClosed = nil
            DispatchQueue.main.async { action?() }
        }
    }
}
