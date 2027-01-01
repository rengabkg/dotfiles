# Repository Guidance

## Purpose

This is a personal macOS/Linux dotfiles repository managed with
[chezmoi](https://www.chezmoi.io/). It provisions shell configuration,
editor and terminal settings, Homebrew packages, and macOS defaults so a new
machine can be set up reproducibly.

## Working Rules

- Edit files in this source repository, not the generated files under `$HOME`.
- Use `chezmoi diff` to preview user-visible changes.
- Do not run `chezmoi apply` unless the user explicitly asks; it modifies the
  home directory and can run provisioning scripts.
- Keep agent-only repository files such as `AGENTS.md` and `CLAUDE.md` in
  `.chezmoiignore` so chezmoi does not copy them into `$HOME`.
- After changing a `.tmpl` shell script, render it with
  `chezmoi execute-template` and validate the output with `bash -n`.

## Common Commands

```bash
# Preview changes to managed dotfiles
chezmoi diff

# Apply all dotfiles and run eligible scripts (only when explicitly requested)
chezmoi apply

# Add or edit a managed home-directory file
chezmoi add ~/.some_config
chezmoi edit ~/.zshrc

# Test a template expression
chezmoi execute-template '{{ .chezmoi.os }}'

# Render and syntax-check a run script
chezmoi execute-template < run_onchange_before_00-install-packages-macos.sh.tmpl | bash -n

# Force all run_onchange scripts to run again (destructive; ask first)
chezmoi state delete-bucket --bucket=scriptState
chezmoi apply
```

## Repository Layout

### Chezmoi naming

- `dot_` becomes `.`; for example, `dot_zshrc` manages `~/.zshrc`.
- `exact_` makes a directory exact, removing unmanaged entries at apply time.
- `run_onchange_before_` runs before file sync when rendered content changes.
- `run_onchange_after_` runs after file sync when rendered content changes.
- `.tmpl` files use chezmoi's Go template syntax and are rendered before use.

### Provisioning

- `.chezmoiexternal.toml` downloads oh-my-zsh, Powerlevel10k, and zsh plugins
  as weekly refreshed archives.
- `macos/brew/common.brewfile` contains everyday applications and utilities
  for every Mac.
- `macos/brew/dev.brewfile` contains development tools for the Mac mini only,
  despite its header comment. Editing that comment would change the checksum and
  make the Mac mini run `brew bundle` again.
- `macos/brew/desktop.brewfile` contains packages only for the Mac mini, which
  is a development machine and homelab server.
- `macos/brew/laptop.brewfile` contains packages only for the MacBook Air,
  including the few development tools it still needs.
- `macos/defaults/stats.plist` contains Stats menu bar preferences for the
  MacBook Air, and `macos/defaults/stats-desktop.plist` those for the Mac mini.
- `private_dot_claude/` contains the Claude Code status line for the Mac mini.
  `modify_settings.json` sets only the `statusLine` entry and keeps the rest of
  `~/.claude/settings.json`, which Claude Code also writes to. `.chezmoiignore`
  skips this directory on other machines, chosen by computer name.
- `macos/` is ignored as a chezmoi target; run scripts consume its files from
  the source directory.

Run scripts execute in lexical order:

1. `run_onchange_before_00-install-packages-macos.sh.tmpl` installs the common
   and machine-specific Brewfiles on macOS. It uses `dev.brewfile` and
   `desktop.brewfile` when the macOS computer name is `Zeus` and
   `laptop.brewfile` otherwise.
2. `run_onchange_after_00-setup-macos-defaults.sh.tmpl` applies macOS defaults
   and the machine's Stats plist on macOS, chosen by computer name in the same
   way.
3. `run_onchange_after_02-setup-rust-toolchain.sh.tmpl` sets up the stable
   Rust toolchain and its development components on the Mac mini.

Python projects and command-line tools are managed with uv, installed by
`macos/brew/dev.brewfile` and `macos/brew/laptop.brewfile`.

GitHub is managed with `gh`, installed by the same two Brewfiles. Sign in once
on each machine with
`gh auth login --web --git-protocol ssh --skip-ssh-key`. Never add its token or
`~/.config/gh/hosts.yml` to this repository.

The first two scripts embed SHA256 hashes of their input files in rendered
comments. Changing an included Brewfile or plist therefore changes the
rendered script and makes chezmoi run it again.

## Gotchas

- Renaming the Mac mini from `Zeus` makes it use `laptop.brewfile` and the
  MacBook Air's Stats plist, and stops installing `dev.brewfile`, setting up
  Rust, and managing `~/.claude`, unless the name in all three scripts and
  `.chezmoiignore` is updated too.
- A plain `run_` script executes on every `chezmoi apply`; the checksum trigger
  pattern only provides stateful reruns with `run_onchange_` scripts.
- The macOS login keychain is locked in SSH sessions, so `gh` and `git push`
  cannot read their credentials. The user must run `security unlock-keychain`
  first.
- `exact_` directories may delete unmanaged files from their destination.
- Template validation should render the whole file, not inspect only the Go
  template expression.
