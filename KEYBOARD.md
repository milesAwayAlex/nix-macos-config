# Keyboard chord cheatsheet

Chords written as typed under Programmer Dvorak. Command-@ is a native macOS
shortcut managed by `modules/darwin/preferences.nix`; the other system-wide
chords come from `modules/home/karabiner/karabiner.json`.
Karabiner mechanics: `ctrl` is consumed by Ctrl mappings; `shift`/`option` pass
through where noted; `cmd` chords exist only where listed - every other
`ctrl+cmd+…` combination passes through raw to macOS.

## Universal

| Chord | Result | Variants |
|---|---|---|
| `^I` | Tab | `shift` → backtab · `^⌘I` → ⌘Tab (app switcher; `+shift` cycles backwards) |
| `^[` | Escape | - |
| `^M` | Return | `shift`/`option` pass through · `^⌘M` → ⌘Return ("send" in most chat/mail apps) |
| `^H` | Backspace | `option` → word-delete · `^⌘H` → ⌘⌫ (delete to line start) · in terminals this posts DEL (0x7f), not raw 0x08 |
| `⌘@` | native "Move focus to active or next window", including across fullscreen displays | system-wide, across apps; Command + physical Caps Lock with our remaps |

## GUI apps only (not in Alacritty)

| Chord | Result | Variants |
|---|---|---|
| `^B` | ← | `shift` = select · `option` = word-back · `^⌘B` → ⌘← (line start; Back in browsers outside text fields) |
| `^F` | → | `shift` = select · `option` = word-forward · `^⌘F` **not captured** - macOS fullscreen toggle |
| `^P` | ↑ | `shift`/`option` pass through · `^⌘P` → ⌘↑ (top of page/document; Finder: parent folder) |
| `^N` | ↓ | `shift`/`option` pass through · `^⌘N` → ⌘↓ (bottom of page/document; Finder: open item) |
| `^W` | ⌥⌫ (delete word back) | not in UTM either: the guest is Linux, whose line discipline and readline have `^W`/`^U` natively, and `⌥⌫`/`⌘⌫` mean nothing to it |
| `^U` | ⌘⌫ (delete to line start) | not in UTM either, as above |

## Spacebar

Space acts as **Shift** while held with another key; pressed and released
alone it posts a space (release within 1 s - a longer lone hold posts
nothing).

## Tmux

Custom controls from `modules/home/tmux.nix`; everything below is
prefix-then-key. Prefix: `^Space` - tap and **release** space before the
command key (space still held acts as shift). A `*` after the `[session]`
tab in the status bar means the prefix is armed.

| Key | Result |
|---|---|
| `v` / `s` | split below / right, inheriting the pane's directory |
| `V` / `S` | same splits, from the session's start directory |
| `c` / `C` | new window right after this one (pane dir) / at the first free slot (start dir) |
| `b` | last window |
| `N` / `P` | next / previous window **with activity** (plain `n`/`p` = any window) |
| `^a` / `^e` | move the current window left / right and follow it (repeats; wraps at the ends) |
| `a` / `A` | then a tab's number: join that tab beside this pane, right / below (its active pane, if it is split) |
| `!` | the reverse: break this pane out into a tab of its own (tmux's default) |
| `B` | last session |
| `Q` | flash pane numbers |
| `q` | toggle the status bar |
| `h j k l` | move between panes |
| `H J K L` | resize by one cell (repeats; flashes the new size) |
| `[` | copy mode - `v` select, `y` yank (stays in copy mode; yank lands on the macOS clipboard) |
| `g` | render clipboard markdown in a 59-column glow split (`q` closes it) |
| `e` | open `~/.scratchpad/scratchpad.md` in a 59-column Vim split, or select its existing window in this session; quitting Vim closes the pane |
| `E` | same, but a new pane opens below at half height; an open scratchpad is selected where it is |
| `y` | copy the pane's whole scrollback to the macOS clipboard |

Alacritty opens a plain login shell. For a second view of an existing session,
run `tmux-view` from another terminal window. With one session (usually `0`),
it uses that session; with several, it uses tmux's default current session.
Use `tmux-view work` to choose a session explicitly (`tmux ls` lists names).
The view shares windows and processes but has
its own selected window. `prefix d` returns to the shell and discards the
view; closing the terminal discards it too. The original session persists.
Panes and the active pane within each shared window are shared, so select
different windows for independent work on two displays.

The scratchpad stays in the invoking session. If its window belongs to an
unrelated session, that window is linked into the current session too.

## Vim

Every custom key from `modules/home/vim/config.vim`; leader is `,`.

| Key | Result |
|---|---|
| `,w` | save |
| `,<CR>` | clear search highlight |
| `gb` / `gB` | next / previous buffer |
| `,sp` | enable Harper prose checking for the session (no off toggle; native Vim spelling stays off) |
| `,y` (scratchpad only) | copy the entire draft, including unsaved edits, to the macOS clipboard; saving and quitting do not copy |
| `*` / `#` (visual) | search down / up for the selection |
| `^T` | NERDTree toggle |
| `^P` | fzf file picker (`:Files`) |
| `,b` | fzf buffer picker (`:Buffers`) |
| `,/` | ripgrep the project (`:Rg`) |

### LSP

Served by yegappan/lsp. Anything a given language server does not implement
reports itself as unsupported rather than failing silently.

| Key | Command | Result |
|---|---|---|
| `gd` / `gy` / `gi` | `:LspGotoDefinition` / `GotoTypeDef` / `GotoImpl` | jump to definition / type definition / implementation |
| `gr` | `:LspShowReferences` | references (backlinks, in markdown) |
| `K` | `:LspHover` | hover popup |
| `,rn` | `:LspRename` | rename symbol across the workspace |
| `,f` | — | format (server, else `formatprg`) |
| `,a` | `:LspCodeAction` | code actions at the cursor, or over a visual range |
| `,qf` | `:LspAutoFix` | apply the fix for this line, when the server offers exactly one |
| `,i` | `:LspOrganizeImports` | organize imports |
| `,cl` | `:LspCodeLens` | run the code lens on this line |
| `,lo` | `:LspDocumentSymbol` | outline of this file |
| `,ls` | `:LspSymbolSearch` | search symbols across the workspace |
| `,n` / `,p` | `:LspDiag next` / `prev` | next / previous diagnostic |
| `,ld` | `:LspDiag show` | all diagnostics for the buffer |

**harper-ls is off until asked for.** `,sp` or `:Harper` starts it and it
attaches to the buffers already open; there is no per-server stop, so it
stays for the rest of the session. In markdown/text/gitcommit `,qf` becomes
`:LspCodeAction only:quickfix`, offering the candidate spellings to pick from:
`:LspAutoFix` only acts when a diagnostic has a single fix, so against
harper's list of suggestions it would do nothing at all. The `only:quickfix`
filter keeps the menu to fixes — `,a` remains the everything-on-offer key.

Useful commands with no key: `:LspFixAll`, `:LspPeekReferences`,
`:LspIncomingCalls` / `:LspOutgoingCalls`, `:LspShowSignature`,
`:LspSelectionExpand` / `:LspSelectionShrink`, `:LspHighlight` (and
`:LspHighlightClear`), `:LspFold`. For debugging a server:
`:LspServer show status`, `:LspServer show capabilities`,
`:LspServer restart`, `:LspServer debug on`.

Insert/command mode pairs:

| Typed | Gives | For |
|---|---|---|
| `((` `[[` `{{` `""` `''` `<>` | `(\|)` | the tight pair, cursor inside |
| `))` `]]` `}}` | `(\| )` | one trailing space, cursor against the opener |
| `))` then space | `( \| )` | the padded form — Nix `{ x = 1; }`, bash `$(( ))` |
| `{{` then `}}` | `{{\| }}` | a Go template; then space, or `- ` for `{{- \| }}` |
| `(<CR>` `[<CR>` `{<CR>` | block | opening line, closing line, cursor indented between |
| ` ``` ` | fenced block | cursor on the opening fence, ready for the language |

**`^L`** jumps past the next closing quote or bracket on the line.

`,f` formats through the language server where it offers formatting, and
through `formatprg` where it does not (SQL → sqlfluff, TS/JS in a node
project → that repo's own prettier); `gq` always uses `formatprg`. Markdown
has keys of its own, all through deno fmt:

| Key | Result |
|---|---|
| `,f` | wrap the buffer at 55, the width a 59-column pane holds beside the line numbers |
| `,F` | wrap the buffer at 80, the shape the file keeps on disk |
| `gw{motion}`, `gww`, visual `gw` or `,f` | wrap those lines at 55; the cursor stays put |
| `gq{motion}` | unwrap: one line per paragraph, for pasting somewhere narrow or handing to a model |

`gggqG` / `gggwG` cover the whole document. Visual-mode `,f` stays on the language server, which formats a
range — prettier reprints whole files and cannot. A `formatprg` that fails
leaves the buffer untouched and reports its first error line.

Completion needs no key: the menu appears as you type. `<C-x><C-o>`
triggers it manually. Accept with `<C-y>`, dismiss with `<C-e>`, move with
`<C-n>` / `<C-p>` — vim's own insert-completion keys.

Recovery: `/usr/bin/vim` runs the old CoC setup untouched — the full path
is the escape hatch, since plain `vi` also resolves to the nix vim.
