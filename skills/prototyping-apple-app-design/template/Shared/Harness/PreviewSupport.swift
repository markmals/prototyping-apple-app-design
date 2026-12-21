import SwiftUI

extension View {
    /// Wires a screen up to a mock for `#Preview`, including the async load.
    ///
    /// Keeps preview blocks to a single line, which is the difference between
    /// previewing every state and previewing only the convenient one. Takes the
    /// variant too, so a direction can be pinned per preview rather than left to
    /// whatever the environment happens to hold.
    func prototypePreview(
        _ condition: MockCondition = .populated,
        variant: Variant = .baseline
    ) -> some View {
        modifier(PrototypePreviewModifier(condition: condition, variant: variant))
    }
}

private struct PrototypePreviewModifier: ViewModifier {
    let condition: MockCondition
    let variant: Variant

    @State private var model: NotesModel

    init(condition: MockCondition, variant: Variant) {
        self.condition = condition
        self.variant = variant
        _model = State(initialValue: .preview(condition))
    }

    func body(content: Content) -> some View {
        content
            .environment(model)
            .environment(\.variant, variant)
            .task { await model.load() }
    }
}
