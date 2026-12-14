# How Emojio works

A Swift menu bar agent uses an annotated session event tap so it can identify the destination of directed input. AppKit resolves characters through the active keyboard layout, including Shift-semicolon on a US keyboard. The opening colon checks the insertion boundary through Accessibility. A short-lived composer accepts ASCII aliases of up to 128 characters. It cancels after 12 seconds of inactivity, a click, an app switch or a mismatch between the token and the text near the cursor.

A sorted index of byte offsets searches the bundled UTF-8 catalogue by prefix. Exact matches take priority. For unmatched queries of 3 to 32 characters, the search also tries single-letter corrections and adjacent transpositions. A non-activating AppKit panel shows up to five distinct results. The screenshots and animation come from this panel with fixed sample queries.

TextEdit can receive several keys before it updates its Accessibility cursor. For directed background input or a lagging cursor, Emojio lets the trigger enter the field and checks the literal text after a 55 ms pause. It retries a lagging range up to twice. Adjacent shortcuts can share a replacement. Separate ranges preserve intervening prose.

In the native range-based path, the agent checks the process, field, cursor and preceding token. It selects the token and writes the result through Accessibility. If a failed write leaves an uncertain selection, it consumes the trigger key to avoid overwriting that selection. An immediate Backspace can restore the typed token.

## Keyboard composition

Discord, VS Code, Google Chrome, ChatGPT and Apple Terminal use the picker as a temporary input buffer. The event tap checks the process and focused field, then supplies the result as Unicode in the completion key event. No preceding text is erased. A colon in the middle of a word stays literal. Escape commits the typed shortcut literally. If focus changes, Emojio refuses to write the pending shortcut into a different field. The normal Backspace behaviour applies where a replacement cannot be verified. Terminal choices are excluded from recent history.

## Privacy

Accessibility access is powerful. The event tap receives keyboard events system-wide. Emojio checks secure input and excludes secure text fields. It keeps the active shortcut and undo context in memory. It stores up to 32 accepted alias names, excluded bundle identifiers and setup state in local defaults. Use **Forget recent choices** to clear the names. Custom shortcuts live in `~/Library/Application Support/Emojio/aliases.json`.

The app has no network client, analytics, typing log or clipboard operations. The separate Python catalogue generator downloads hash-pinned Unicode 18.0 and CLDR 49 inputs. Its coverage check compares all output characters against all named letters, marks, numbers, punctuation, symbols, space separators and the fully qualified emoji and component sets.

## Verification on Apple silicon

| Check | Result |
| --- | --- |
| Source comparison | 172,636 printable characters, 3,963 fully qualified emoji, 9 components. Overlap yields 175,406 distinct outputs. |
| Swift lookup and parser | All 178,906 aliases round-tripped byte for byte. 100,000 randomized editing sequences passed. |
| Search | 0.069 ms p95 over 2,000 mixed queries in an optimized build. |
| Panel | 2.1 to 16.4 ms for 13 local search and panel submissions. This excludes host accessibility calls and display refresh. |
| Installed process | 0.0% CPU at idle samples, 82 to 87 MiB RSS, 28 MB physical footprint at the first sample. RSS exceeded the 50 MB target. |
| Launch at login | Registered and enabled. A fresh login was not exercised. |

## Compatibility

| Surface | Evidence |
| --- | --- |
| Native AppKit text view | Local field test passed exact expansion, Tab, arrows, undo, Escape, cursor changes and focus changes. The test calls the handler directly. |
| TextEdit | Version 1.0.1 passed 24 directed keyboard trials in a real TextEdit document, covering exact and partial shortcuts, Tab, Escape, boundaries, adjacent shortcuts and intervening prose. Immediate Backspace restored the last shortcut. These tests used automated keystrokes. |
| Discord for Mac | Both `:sob:` and `:sku` followed by Tab rendered the expected emoji in an unsent message. |
| VS Code | Verified both shortcuts in an untitled editor, including partial and full-name Tab completion. The editor must have focus. A highlighted IntelliSense suggestion can leave a shortcut literal until dismissed. |
| Chrome, ChatGPT for Mac and Apple Terminal | Configured for picker composition. Local handler tests passed. Live host behaviour remains unverified. |

To check a host, type `:sob:` at the start of a blank document and confirm the sobbing face appears. On a new line type `:sku` and press Tab. Try Escape, moving the caret and switching fields before Tab. Confirm that only a matching active shortcut is replaced. Never use a real password for testing.
