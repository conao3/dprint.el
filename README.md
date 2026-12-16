<p align="center"><img src="docs/assets/banner.png" alt="dprint.el" width="880"></p>

<p align="center"><strong>Format Emacs buffers with dprint</strong></p>

<p align="center"><a href="https://elispore.conao3.com/?q=repo:conao3/dprint.el"><img src="https://img.shields.io/static/v1?label=elispore&message=dprint.el&color=c96442" alt="Elispore"></a> <a href="LICENSE"><img src="https://img.shields.io/github/license/conao3/dprint.el" alt="License"></a> <a href="https://github.com/conao3/dprint.el/stargazers"><img src="https://img.shields.io/github/stars/conao3/dprint.el?style=flat" alt="GitHub stars"></a></p>

<p align="center"><a href="#installation">Installation</a> | <a href="#usage">Usage</a> | <a href="#configuration">Configuration</a> | <a href="#license">License</a></p>

<h1>dprint.el</h1>

Emacs integration for [dprint](https://dprint.dev/), a fast and pluggable code formatter.

## Overview

dprint.el formats local file buffers with the plugins configured for the project.
Use it on demand or enable formatting before saving for selected buffers.

## Requirements

- Emacs 25.1 or later
- [dprint](https://dprint.dev/install/) installed and available in your PATH

## Installation

### Using package.el on Emacs 29 or later

```elisp
(package-vc-install "https://github.com/conao3/dprint.el")
```

### Manual Installation

Clone this repository and add it to your load path:

```elisp
(add-to-list 'load-path "/path/to/dprint.el")
(require 'dprint)
```

## Usage

Format the current buffer:

```
M-x dprint-prettify
```

You can bind this to a key for quick access:

```elisp
(global-set-key (kbd "C-c f") #'dprint-prettify)
```

Enable or disable formatting on save for the current buffer with
`M-x dprint-format-on-save-mode`. To enable it for a major mode:

```elisp
(add-hook 'js-mode-hook #'dprint-format-on-save-mode)
```

If dprint reports an error, manual formatting leaves the buffer intact.
When saving, Emacs reports the error and writes your unformatted edits.

## Configuration

dprint discovers the project configuration from the file's directory and
applies its inclusion and exclusion rules. See the
[dprint configuration documentation](https://dprint.dev/config/) for setup.
Set `dprint-executable` if the executable is outside Emacs's `exec-path`.

To use a different dprint configuration for one buffer, set
`dprint-config-file` there. A relative path is resolved from the visited
file's directory, not from Emacs's current working directory. Leave the
option at `nil` to use normal project discovery.

For example, to use a shared configuration one directory above the
current file:

```elisp
(setq-local dprint-config-file "../shared-dprint.json")
```

This applies to both manual formatting and format on save. The file must
be local and readable. As with normal project discovery, only use
configuration files and plugins you trust.

## Development

Run `make check` to lint, byte-compile, and test the package. The tests
use a local stand-in for dprint and do not require network access.

## Related Projects

- [dprint](https://github.com/dprint/dprint) - The core formatter
- [dprint plugins](https://dprint.dev/plugins/) - Available formatting plugins

## License

This project is licensed under the GNU General Public License v3.0. See [LICENSE](LICENSE) for details.

## Author

Naoya Yamashita ([@conao3](https://github.com/conao3))
