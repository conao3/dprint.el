<p align="center"><img src="docs/assets/banner.png" alt="dprint.el" width="880"></p>

<p align="center"><strong>Format Emacs buffers with dprint</strong></p>

<p align="center"><a href="https://elispore.conao3.com/?q=repo:conao3/dprint.el"><img src="https://img.shields.io/static/v1?label=elispore&message=dprint.el&color=c96442" alt="Elispore"></a> <a href="LICENSE"><img src="https://img.shields.io/github/license/conao3/dprint.el" alt="License"></a> <a href="https://github.com/conao3/dprint.el/stargazers"><img src="https://img.shields.io/github/stars/conao3/dprint.el?style=flat" alt="GitHub stars"></a></p>

<p align="center"><a href="#quick-start">Quick Start</a> | <a href="#example">Example</a> | <a href="#configuration">Configuration</a> | <a href="#license">License</a></p>

Running external formatters by hand interrupts editing, and naive buffer replacement resets point, window scroll, and undo state even when formatting produces no changes. `dprint.el` formats local file buffers via `dprint fmt --stdin <file>` while preserving cursor position and skipping buffer writes on no-op runs.

## Quick Start

Requires Emacs 25.1+ and `dprint` on your `PATH`.

On Emacs 29+:

```elisp
(package-vc-install "https://github.com/conao3/dprint.el")
```

Or add a local checkout to `load-path`:

```elisp
(add-to-list 'load-path "/path/to/dprint.el")
(require 'dprint)
```

## Example

Format the current buffer on demand with `M-x dprint-prettify`, or enable automatic formatting on save for specific major modes:

```elisp
(require 'dprint)

(add-hook 'typescript-ts-mode-hook #'dprint-format-on-save-mode)
(add-hook 'json-ts-mode-hook #'dprint-format-on-save-mode)
```

When `dprint-format-on-save-mode` encounters a formatter error during `before-save-hook`, it prints the error message in the echo area and allows the save to proceed with your edits intact.

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `dprint-executable` | `"dprint"` | Path or command name for the `dprint` binary. |
| `dprint-config-file` | `nil` | Optional explicit path to a local `dprint.json` configuration file. |

## Capabilities

- **Safe buffer replacement**: `dprint-prettify` widens narrowed buffers and restores the restriction afterward. It uses `replace-buffer-contents` when available, falls back to preserving point, mark, and window positions on Emacs 25, handles both unibyte and multibyte buffers, and avoids touching undo or modified state when output matches the buffer.
- **Clear error handling**: Rejects read-only buffers, non-file buffers, remote files, missing directories, missing executables, and unreadable or non-local config files. Non-zero `dprint` exits raise a `user-error` containing stderr diagnostics.
- **Format on save**: `dprint-format-on-save-mode` attaches `dprint--before-save` locally to `before-save-hook`.

## License

Licensed under the GNU General Public License v3.0. See [LICENSE](LICENSE).
