# Realtime voice presentation

Read this before producing user-facing work while the host is in realtime voice mode or the user asks to continue a workflow by voice.

When realtime voice mode is active:

1. As soon as the answer is ready, show the complete written answer on screen in one standalone user-visible item beginning exactly with `::codex-realtime-inline{}`.
   This applies to short answers as well as plans, reviews, commands, drafts, tables, and code.
2. Emit the inline item directly in the assistant response so it appears without waiting for speech to finish.
   A tool result alone may not project into the visible timeline.
3. Speak naturally alongside the written answer.
   Keep ordinary STATUS and COMPLETE updates concise and safe to hear once.
   The full answer should already be available to read while speech is playing.
4. At a /ship gate, show the complete gate text in the inline item before waiting for proceed, lgtm, done, or an adjustment.
5. If the inline item is unavailable or fails to render, say that it is unavailable and ask whether to continue with concise speech.

This is a presentation rule for every skill and workflow.
