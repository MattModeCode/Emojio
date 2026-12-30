<div align="center">
  <img src="docs/icon.png" width="96" alt="">
  <h1>Emojio</h1>
  <p>Type emoji and Unicode symbols by name in macOS text fields.</p>
  <p>
    <a href="https://github.com/MattModeCode/Emojio/actions/workflows/build.yml"><img alt="Build and test status" src="https://github.com/MattModeCode/Emojio/actions/workflows/build.yml/badge.svg?branch=main"></a>
    <a href="https://github.com/MattModeCode/Emojio/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/MattModeCode/Emojio"></a>
    <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-blue"></a>
  </p>
  <p>
    <a href="https://github.com/MattModeCode/Emojio/releases/latest">Download for Apple silicon</a> ·
    <a href="#keyboard-shortcuts">Keyboard shortcuts</a> ·
    <a href="#compatibility">Compatibility</a> ·
    <a href="#build-from-source">Build from source</a>
  </p>
</div>

<p align="center"><img src="docs/picker.gif" width="380" alt="The suggestion panel narrows results for skull and moves the selection through hearts and arrows."></p>

Type `:lam` and press <kbd>Tab</kbd> to insert the highlighted symbol. If you know the exact name, type `:lambda:` to insert λ directly. The picker stays beside the caret so you can keep typing in your document.

Emojio runs offline in the menu bar and requires macOS 13 or later.

## Installation

1. [Download Emojio.zip](https://github.com/MattModeCode/Emojio/releases/latest/download/Emojio.zip), unzip it and move **Emojio** to Applications.
2. Open the app and grant access in **System Settings → Privacy & Security → Accessibility**.
3. Look for the smiling face in the menu bar. In TextEdit, type `:pi:` at the start of a line or after a space. You should see π. Pasted shortcuts stay literal.

The public build uses an ad hoc signature and has no Apple notarization. If macOS blocks it, [build from source](#build-from-source).

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| `:` | Start a search. Recent choices appear first. |
| ↑ or ↓ | Select a result. |
| <kbd>Tab</kbd> | Insert the highlighted result, including a suggested spelling correction. |
| Closing `:` | Insert an exact match. Unknown names stay as typed. |
| <kbd>Esc</kbd> | Close the picker and keep what you typed. |
| Backspace immediately after insertion | Restore the shortcut in compatible fields with readable and writable ranges. Other fields use normal deletion. |

<details>
<summary>Picker examples and appearance</summary>

<table>
<tr><td><img src="docs/sku.png" alt="Skull suggestions" width="326"><br><code>:sku</code> finds skull and skunk.</td>
<td><img src="docs/lam.png" alt="Lambda suggestions" width="326"><br><code>:lam</code> finds both forms of lambda.</td></tr>
<tr><td><img src="docs/heart.png" alt="Heart suggestions" width="326"><br><code>:heart</code> includes heart eyes and heart with ribbon.</td>
<td><img src="docs/arrow.png" alt="Arrow suggestions" width="326"><br><code>:arrow</code> lists directions.</td></tr>
</table>

The picker uses Liquid Glass on macOS 26 and later. It follows your accent colour and light or dark appearance. On earlier systems or with Reduce Transparency enabled, Emojio uses the system popover material.

</details>

## Custom shortcuts

Choose **Edit shortcuts** from the menu bar. Save a JSON object, then choose **Reload shortcuts**.

```json
{
  "circle_ratio": "π",
  "approx_equal": "≈"
}
```

Each name maps to one character. Use lowercase ASCII letters, digits, underscores, plus signs or minus signs. Custom names take precedence over built-in names.

Emojio learns from your last 32 choices on this Mac. If you often use `:pensive:`, typing `:pen` can highlight pensive first. Press Tab to accept it, or type the closing colon in `:pen:` to insert the pen. **Forget recent choices** resets both the suggestions and the recent list.

Choose **How to use Emojio** in the menu bar for a quick guide. You can also pause Emojio, disable it for the active app or change **Open at login**.

## Compatibility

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
