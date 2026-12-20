# How Emojio works

A Swift menu bar agent uses an annotated session event tap so it can identify the destination of directed input. AppKit resolves characters through the active keyboard layout, including Shift-semicolon on a US keyboard. The opening colon checks the focused field and uses the preceding key and available cursor information to detect a word boundary. A short-lived composer accepts ASCII aliases of up to 128 characters. It cancels after 12 seconds of inactivity, a click, an app switch or a mismatch between the token and the text near the cursor.

A sorted index of byte offsets searches the bundled UTF-8 catalogue by prefix. A bare colon shows recent choices first. Once you type a prefix, a match chosen at least twice in the last 32 selections can outrank a built-in exact match if you chose it more often. The displaced exact match stays second. Exact custom shortcuts always lead. Tab accepts the highlighted suggestion and a closing colon always uses exact lookup.

For unmatched queries of 3 to 32 characters, the search also tries single-letter corrections and adjacent transpositions. A non-activating AppKit panel shows up to five distinct results. The panel keeps a single NSGlassEffectView on macOS 26 and later, with a native popover material for older systems and Reduce Transparency. The screenshots and animation use AppKit view captures with fixed queries. They show layout and selection without the live desktop refraction.

## Keyboard composition

Every supported text field uses the same event handler. The picker holds the shortcut in memory. The handler checks the receiving process and focused element, then delivers the result as Unicode in the completion key event. It can work without writable Accessibility ranges. Escape commits the literal shortcut. When focus moves, the app refuses to insert pending text in a different field.

Backspace restores a shortcut only when the field, cursor, exact inserted text and writable selection can be verified. Otherwise the host handles deletion. Apple Terminal is excluded from shortcut history and Accessibility writes. Terminal programs may not report password prompts to macOS. Pause Emojio for sensitive terminal input.

## Privacy

Accessibility access is powerful. The event tap receives keyboard events system-wide. Emojio checks secure input and excludes secure text fields. It keeps the active shortcut and undo context in memory. It stores the last 32 accepted alias names, including repeats, excluded bundle identifiers and setup state in local defaults. Use **Forget recent choices** to clear the names and reset predictions. Custom shortcuts live in `~/Library/Application Support/Emojio/aliases.json`.

The app has no network client, analytics, typing log or clipboard operations. The separate Python catalogue generator downloads hash-pinned Unicode 18.0 and CLDR 49 inputs. Its coverage check compares all output characters against all named letters, marks, numbers, punctuation, symbols, space separators and the fully qualified emoji and component sets.

## Verification on Apple silicon

| Check | Result |
| --- | --- |
| Source comparison | 172,636 printable characters, 3,963 fully qualified emoji, 9 components. Overlap yields 175,406 distinct outputs. |
| Swift lookup and parser | All 178,906 aliases round-tripped byte for byte. 100,000 randomized editing sequences passed. |
| Search | 0.069 ms p95 over 2,000 mixed queries in an optimized build. |
| Panel | The original 1.0 picker took 2.1 to 16.4 ms for 13 local search and panel submissions. The glass picker has not been benchmarked. This excludes host accessibility calls and display refresh. |
| Installed process | 0.0% CPU at idle samples, 82 to 87 MiB RSS, 28 MB physical footprint at the first sample. RSS exceeded the 50 MB target. |
| Launch at login | Registered and enabled. A fresh login was not exercised. |

## Compatibility

| Surface | Evidence |
| --- | --- |
| Native AppKit text view | Local field test passed exact expansion, Tab, arrows, undo, Escape, cursor changes and focus changes. The test calls the handler directly. |
| TextEdit | Version 1.1.0 expanded `:sob:`, `:sku` with Tab and `:pi:` in a single burst. Backspace deleted π instead of restoring the shortcut in that run. |
| Discord for Mac | Both `:sob:` and `:sku` followed by Tab rendered the expected emoji in an unsent message. |
| VS Code | Verified both shortcuts in an untitled editor, including partial and full-name Tab completion. The editor must have focus. A highlighted IntelliSense suggestion can leave a shortcut literal until dismissed. |
| Chrome, ChatGPT for Mac and Apple Terminal | The shared handler passed local tests. Live host behaviour remains unverified. |

To check a host, type `:sob:` at the start of a blank document and confirm the sobbing face appears. On a new line type `:sku` and press Tab. Try Escape, moving the caret and switching fields before Tab. Confirm that only a matching active shortcut is replaced. Never use a real password for testing.
