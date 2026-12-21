import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// THE REVIEW SURFACE
//
// Xcode's canvas lists the previews belonging to the file you have open, so the
// previews next to each screen are only reachable one screen at a time. This file is
// the other view of the same work: open it and the canvas lists every idea in the
// prototype as its own named entry, ready to scroll or pin side by side.
//
// Its contents are exactly this, and nothing else:
//
//   • one `#Preview("<name>")` per idea — per screen, per state, per direction
//   • each body is one screen expression plus `.prototypePreview(…)`
//   • one preview per idea, named for the idea
//
// The canvas draws the device frame and owns the device picker. A preview that builds
// its own grid of scaled tiles gets clipped to a single phone, because the canvas
// frames what the preview returns.
//
// Views with no screen of their own — a card, a row, a chart — are the one exception:
// give those `traits: .sizeThatFitsLayout` for a frameless canvas, or
// `.fixedLayout(width:height:)` for a specific one.
//
// These duplicate the previews beside each screen on purpose. This file is a review
// surface, not the source of truth for any one screen.
// ─────────────────────────────────────────────────────────────────────────────

#if DEBUG

// MARK: - Every screen

#Preview("Note List") {
    NoteListScreen()
        .prototypePreview()
}

#Preview("Note Detail") {
    NavigationStack {
        NoteDetailScreen(note: Note.fixtures[0])
    }
    .prototypePreview()
}

// MARK: - The four load phases
//
// Every data-backed screen owes an answer to all four.

#Preview("Notes — Loading") {
    NoteListScreen().prototypePreview(.slow)
}

#Preview("Notes — Empty") {
    NoteListScreen().prototypePreview(.empty)
}

#Preview("Notes — Loaded") {
    NoteListScreen().prototypePreview(.populated)
}

#Preview("Notes — Failed") {
    NoteListScreen().prototypePreview(.failing)
}

// MARK: - Appearance

#Preview("Notes — Dark") {
    NoteListScreen()
        .prototypePreview()
        .preferredColorScheme(.dark)
}

// MARK: - Directions
//
// Add one preview per `Variant` case once there is more than one direction to compare.

#Preview("Notes — Baseline") {
    NoteListScreen()
        .prototypePreview(.populated, variant: .baseline)
}

#endif
