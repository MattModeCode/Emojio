<p align="center"><img src="docs/icon.png" width="92" alt=""></p>
<h1 align="center">Emojio</h1>
<p align="center">Type <code>:sku</code>, press Tab and get a skull. Type <code>:pi:</code> and get π.</p>
<p align="center"><a href="https://github.com/MattModeCode/Emojio/releases/latest">Download for Apple silicon</a> · macOS 13+ · MIT</p>
<p align="center"><img src="docs/picker.gif" width="380" alt="The suggestion panel narrows results for skull and moves the selection through hearts and arrows."></p>

Emojio runs in the menu bar and suggests emoji and Unicode symbols in compatible Mac text fields. It works offline. The picker appears beside the caret and leaves your keyboard focus in the document.

The picker uses Liquid Glass on macOS 26 and later. It follows your accent colour and light or dark appearance. On earlier systems or with Reduce Transparency enabled, Emojio uses the system popover material.

## Get started

1. Download the release, unzip it and move **Emojio** into Applications. The public build is ad hoc signed and unnotarized. If macOS blocks it, you can [build from source](#build-from-source).
2. Open Emojio. Enable it under **System Settings → Privacy & Security → Accessibility**. A smiling face in the menu bar means Emojio is ready. Choose **How to use Emojio** there for a quick guide.
3. At the start of a line or after a space, try `:sob:`, `:lambda:`, `:degrees:` or `:infinity:`. Type the keys individually. Pasting a shortcut leaves it literal.

| Key | Action |
| --- | --- |
| `:` | Start a search. Recent choices appear first. |
| ↑ or ↓ | Select a result. |
| Tab | Insert the highlighted result, including a suggested spelling correction. |
| Closing `:` | Insert an exact match. Unknown names stay as typed. |
| Esc | Close the picker and keep what you typed. |
| Backspace immediately after insertion | Restore the shortcut in compatible fields with readable and writable ranges. Other fields use normal deletion. |

<table>
<tr><td><img src="docs/sku.png" alt="Skull suggestions" width="326"><br><code>:sku</code> finds skull and skunk.</td>
<td><img src="docs/lam.png" alt="Lambda suggestions" width="326"><br><code>:lam</code> finds both forms of lambda.</td></tr>
<tr><td><img src="docs/heart.png" alt="Heart suggestions" width="326"><br><code>:heart</code> includes heart eyes and heart with ribbon.</td>
<td><img src="docs/arrow.png" alt="Arrow suggestions" width="326"><br><code>:arrow</code> lists directions.</td></tr>
</table>

## Make it yours

Emojio learns from your last 32 choices on this Mac. If you often use `:pensive:`, typing `:pen` can highlight pensive first. Press Tab to accept it, or type the closing colon in `:pen:` to insert the pen. **Forget recent choices** resets both the suggestions and the recent list.

Use the menu bar to pause Emojio, disable it in the active app, forget recent choices or change **Open at login**. To add a shortcut, choose **Edit shortcuts**, save a JSON object like `{"circle_ratio":"π","approx_equal":"≈"}`, then choose **Reload shortcuts**. Use lowercase ASCII letters, numbers, underscores, plus or minus signs and a single character per value. Custom names take precedence.

## Where it works

Emojio uses one system-wide keyboard handler. It holds the shortcut in the picker until you choose a result. The focused control must identify itself as a text field through macOS Accessibility and accept Unicode keyboard input. In VS Code, dismiss IntelliSense with Escape if it has focus.

Both exact and Tab completion passed live tests in Discord, VS Code and TextEdit. Chrome, ChatGPT and Terminal still need live verification. Backspace can delete the inserted character when the app reports a stale cursor or cannot update the selected text.

Emojio skips secure input, input methods with composition and fields it cannot verify. A missing caret rectangle places the picker at the pointer. Font support varies by macOS version.

[Compatibility, privacy and measurements](docs/engineering.md) · [Unicode data licence](Data/UNICODE-LICENSE.txt)

## Build from source

With the macOS 26 SDK from Xcode 26 or later installed, run these commands in the project directory.

```sh
make test
make zip
```

Move `build/Emojio.app` to Applications and open it. To sign with your local development identity, run `make app SIGN="Apple Development"`. Rebuilding with an ad hoc signature may require granting Accessibility again.

Run `make field-test` in a desktop session with a standard keyboard layout. It opens a temporary test window. Run `python3 Tools/catalog.py --check` to verify the bundled catalogue against pinned upstream downloads.
