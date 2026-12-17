# Decisions

Operating conventions for this repo, ADR-lite: one numbered entry per
decision — **Decision / Why / Revisit when**. Append new entries; supersede an
old one by striking it through and pointing at its replacement, never by
deleting. The principles behind the whole endeavor live in [PLAN.md](PLAN.md);
this file is the durable "how".

## D1 — Activation scripts: tool sourcing *(2026-08-18)*

**Decision.** Comparison tools are store-pinned — `${pkgs.diffutils}/bin/cmp`
for single files, `${pkgs.diffutils}/bin/diff -rq` for directory trees.
POSIX-universal basics (`mkdir`, `cp`, `rm`, `install`) ride the activation
PATH bare. Exported modules must be self-contained: no `/usr/bin` paths, no
PATH assumptions beyond the basics.

**Why.** `/usr/bin` tools are unpinned (Apple changes them between macOS
releases) and absent on Linux, which `modules/home/` may serve later. Store
paths are locked by the flake — identical bytes on every host, forever, until
a deliberate lock bump.

**Revisit when.** A module needs a tool whose closure cost actually matters,
or `modules/home` lands on a non-nix host.

## D2 — Managed config files: symlink first, converge-copy as fallback *(2026-08-15)*

**Decision.** Home-manager store symlinks are the default delivery for managed
files. When the consuming app mishandles symlinks, fall back to
copy-on-activation guarded by an equality check. Converge semantics: the repo
copy is canonical; drift in the live file is overwritten on every switch (with
a message in the output); the guard keeps no-op switches genuinely no-op.

**Why.** Karabiner, by live test: its file watcher misses edits made through a
symlink, and GUI writes replace the link with a plain file. The equality guard
preserves the idempotence gate and avoids needless app reloads.

**Revisit when.** A managed file needs bidirectional editing (then
`mkOutOfStoreSymlink` or a different ownership story per file).

## D3 — Module layout: host identity vs. portable policy *(2026-08-15)*

**Decision.** Host identity (`nixpkgs.hostPlatform`, `system.primaryUser`,
the user's home, `system.stateVersion`) lives in `hosts/<alias>.nix`. Portable
policy lives in `modules/darwin/` and `modules/home/`. Policy numbers a host
may reasonably tune are set with `lib.mkDefault`.

**Why.** `stateVersion` is per-host by definition (set once at that host's
first install); usernames can differ; shared policy in one place prevents
copy-paste drift, and `mkDefault` keeps a host override one plain assignment
away.

*2026-09-17:* D25 sharpens this — the home path and the home-manager user are
derived from `system.primaryUser` rather than stated, and `home.stateVersion`
joins the list.

**Revisit when.** A third host class appears (Linux metal/VM) and the split
needs another layer.

## D4 — Garbage collection: scheduled + reactive, never bare `-d` *(2026-08-15)*

**Decision.** Two mechanisms: scheduled (`nix.gc.automatic` weekly with
`--delete-older-than 14d`, plus weekly store optimise) and reactive
(`nix.settings.min-free` 10 GiB / `max-free` 20 GiB). Manual GC goes through
`just gc`, which encodes the same `--delete-older-than 14d` form. Bare
`nix-collect-garbage -d` is banned.

**Why.** The schedule keeps things tidy; the reactive floor is what actually
prevents disk-full mid-operation (a real past incident). Bare `-d` deletes all
previous generations — the rollback story.

**Revisit when.** Disk-pressure patterns change (large local builds,
`nix.linux-builder`).

## D5 — Vendored third-party artifacts require provenance *(2026-08-17)*

**Decision.** Any third-party artifact vendored into the repo gets a
provenance chain: fetch the official distribution, verify a pinned checksum
(vendor- or Homebrew-published), diff against any locally installed copy, and
record the chain in a comment at the vendoring site.

**Why.** The repo is public; "reviewable beats clever" extends to bytes we
redistribute. Precedent: Programmer Dvorak 1.2.13 bundle (sha256
`842ffaf…006`, chain recorded in `modules/darwin/input/default.nix`).

**Revisit when.** An artifact can't be checksum-chained — then reconsider
vendoring it at all.

## D6 — Update model: release train, matched sets, deliberate pulls *(2026-08-15)*

**Decision.** nixpkgs rides the stable release train as a matched set
(`nixpkgs-XX.YY-darwin` + `nix-darwin-XX.YY` + home-manager `release-XX.YY`),
bumped together roughly twice a year. Machines consuming this repo's modules
as a flake input pull updates deliberately (`nix flake update
nix-macos-config` + rebuild), never automatically.

**Why.** Boring beats fresh for machine config; matched sets avoid the classic
nixpkgs/nix-darwin version-mismatch footgun; deliberate pulls mean no surprise
keyboard behavior mid-week.

**Revisit when.** A forced macOS update needs master-only nix-darwin fixes
(escape hatch: flip to unstable, three input lines), or package freshness
hurts in Phase 4 (surgical secondary unstable input).

*2026-12-04:* From 26.11 the nixpkgs half of the set is `nixpkgs-26.11`, with
no `-darwin` suffix. `nixpkgs-26.11-darwin` answers 404 on GitHub and on
channels.nixos.org; the branches that exist are `nixpkgs-26.11`,
`nixos-26.11` and `release-26.11`. `nixpkgs-26.11` has a channel, and it is
the nixpkgs input nix-darwin-26.11's own flake names. So the 26.11 set is
`nixpkgs-26.11` + `nix-darwin-26.11` + home-manager `release-26.11`. The same
release dropped x86_64-darwin, which no host here uses.

## D7 — Git hooks: versioned in-repo, activated per clone *(2026-08-15)*

**Decision.** Hooks live in `.githooks/` under version control and are
activated once per clone with `git config core.hooksPath .githooks`. Hook
scripts must work without repo tooling on PATH (the gitleaks hook falls back
to `nix run` with a hardcoded `/nix/var/nix/profiles/default/bin/nix` for
non-interactive shells). CI re-runs the same scan as a backstop.

**Why.** `.git/hooks` is never transmitted by design; versioning the hook and
paying one activation line per clone gets every machine protected by the same
reviewed script. The PATH-independence covers GUI git clients and tool
harnesses.

**Revisit when.** Phase 4's `programs.git` includeIf makes the activation
declarative, or a hook needs ordering/multiplexing.

**Update 2026-08-18.** Activation is now declarative on HM-configured
machines: a `hasconfig:remote.*.url` include in `modules/home/git.nix` sets
`core.hooksPath` for any clone of this repo (D9). The manual `git config`
line remains only for machines without this HM config. The versioned-hooks
convention itself stands.

## D8 — Flake module exports named by module class *(2026-08-18)*

**Decision.** Exported module outputs are named after the module class they
target: `homeModules.*` (home-manager) and `darwinModules.*` (nix-darwin),
mirroring upstream's `nixosModules.*`. `homeManagerModules` is the legacy
spelling this repo migrated from.

**Why.** The class convention names the platform, not the implementing tool
(nobody writes `nixDarwinModules`). Our pinned home-manager release documents
`homeModules`, and flake-parts defines it as a typed option — the direction of
travel. Verified 2026-08-18 that no tooling on our train treats either
spelling specially (`nix flake show` marks both `unknown`), so the rename cost
was purely the one consumer, coordinated at its next input bump.

**Revisit when.** Nix's known-outputs list or the HM ecosystem blesses a
different name.

## D9 — Git global config: HM owns the XDG file, `~/.gitconfig` is the machine's *(2026-08-18)*

**Decision.** Declarative git config lives in `~/.config/git/config`
(`programs.git`). `~/.gitconfig` is deliberately unmanaged — reserved for
machine-local and IT/EDR-pushed entries (on `work`: Aikido's
`http.sslCAInfo`). Git reads it after the XDG file, so its keys override
ours by design.

**Why.** IT tooling rewrites `~/.gitconfig` (observed 2026-08-17); managing
that file declaratively would be a tug-of-war. The two-file split gives HM
full ownership of one file and the machine full ownership of the other,
with a defined precedence.

**Revisit when.** An IT-pushed key starts overriding something we care
about (then: contest it per-repo with local config, or negotiate with IT).

## D10 — Shell config: HM owns the bash files, `~/.bashrc.local` is the machine's *(2026-08-18)*

**Decision.** `programs.bash` owns `.bashrc`/`.bash_profile`/`.profile`/
`.bash_logout`. The last line of the managed bashrc sources
`~/.bashrc.local` if present — an unmanaged, machine-local file for IT/EDR
cert exports (Aikido) and anything one machine alone needs on PATH. Secrets
never go in managed shell files; ambient-env secrets move to 1Password wiring
when that step lands.

**Why.** Same split as D9, adapted: bash has no native two-global-files
mechanism, so the hook provides one. Aikido rewrites shell rc files in
place (observed 2026-08-18) — HM ownership without a hook would either lose
those writes or clobber-loop.

**Known failure mode.** Aikido updates target `.bashrc`/`.profile` directly;
against HM's read-only symlinks that fails or replaces the link. The next
`just switch` then complains ("existing file in the way") — the fix is
moving the fresh Aikido block into `~/.bashrc.local` and re-switching.

Removal has the converse gap (observed 2026-12-11 on `work`): Aikido's
uninstaller cleans only the files it wrote itself (`pip.conf`), so the
block moved into `~/.bashrc.local` and the one in `~/.gemrc` survive it,
still naming the deleted bundles. Their `SSL_CERT_FILE`/`CURL_CA_BUNDLE`
then fail curl and every OpenSSL tool with error 77, and the
`NODE_EXTRA_CA_CERTS` makes Node warn. After an uninstall, delete the
`# aikido-endpoint-*-start`…`-end` blocks from both files and `just switch`
to re-aim D32's link.

Aikido's successor, Spare Device Protection (2026-12-11), writes its exports
to `~/.zshenv` alone and leaves the bash files untouched. `~/.bashrc.local`
evaluates that block out of `~/.zshenv` at each shell start, so bash follows
its updates and loses the exports when its uninstaller removes the block.

**Revisit when.** Aikido's write behavior turns out to be more aggressive
than observed, or the 1Password/secrets step re-homes what the hook carries.

## D11 — Out-of-nixpkgs vim plugins ride flake inputs *(2026-08-19)*

**Decision.** Vim plugins deliberately kept outside nixpkgs (first:
yegappan/lsp) are consumed as `flake = false` inputs and built inside the
module with `vimUtils.buildVimPlugin`. The module stays a regular path
export (`homeModules.vim`) and takes the plugin source as a module arg;
each consuming flake supplies it via home-manager's `extraSpecialArgs`
(`vim9-lsp = inputs.vim9-lsp;`). A consumer of the export reaches the
exact pinned source transitively — on `personal`, when it ran its own flake:
`inputs.nix-macos-config.inputs.vim9-lsp`. Bumping is `just update
vim9-lsp`.

**Why.** `flake.lock` is already this repo's pinning mechanism: the same
deliberate update ritual as the release train, no fetchFromGitHub
rev-and-hash surgery. Staying out of nixpkgs is a feature here — full
control over the version of the plugin that defines the editing
experience, decoupled from the D6 release train. A wrapper-module export
(closing over the input via `_module.args`) was tried first and worked,
but made vim a special case among otherwise-uniform path exports; one
visible arg line per consumer is more transparent than one invisible
wrapper.

*2026-09-17:* `personal` is in this flake (Phase 6), so the consumer path
above is history; the arg line stays as the export's contract.

**Revisit when.** The plugin lands in nixpkgs (upstreaming intent noted in
PLAN, after the dust settles), or the pattern multiplies — several
arg-taking modules would argue for an overlay instead.

## D12 — Runtimes and cloud CLIs are declared, not version-managed *(2026-08-20)*

**Decision.** Language runtimes and vendor CLIs come from nixpkgs at a
pinned attribute (`nodejs_22`, `kubectl`, `google-cloud-sdk`), and the
imperative version manager in front of them is retired — nvm first, with
`tfswitch`/`pyenv`/`jenv` to follow as those toolchains land. Where a tool
has its own plugin mechanism that writes into its install directory
(`gcloud components install`), the components move into the derivation
(`withExtraComponents`). Per-project divergence is the exception and is
handled at the project boundary: `nix shell nixpkgs#nodejs_20` for a
one-off, dev shells + direnv if it becomes routine.

**Why.** The managers were not being used as managers — the pinned versions
went stale by years and the dispatched `kubectl` drifted eight minors from
the control planes it talked to. An imperative updater only helps if someone
runs it, and nobody does; the lock bump is the update ritual that actually
happens. The one genuine per-repo variance is pnpm, and `packageManager`
already encodes it: the packaged launcher re-execs whatever a repo names, so
no manager is needed for that either.

**Revisit when.** A repo pins a node major the pinned one cannot satisfy
(then: dev shell, not nvm), or a vendor CLI ships a component that nixpkgs
does not carry.

## D13 — Config a tool rewrites at runtime stays the tool's *(2026-08-20)*

**Decision.** HM manages config files their program only reads. Files the
program itself rewrites during normal use are left alone unless the file is
stable in practice and worth the converge-copy machinery (D2). First
refusal: `~/.claude/settings.json` — the harness writes model, theme and
plugin state into it. Same reasoning keeps `~/.npmrc` unmanaged (npm writes
registry auth tokens there; the global prefix is set by env var instead) and
`~/.config/gh/hosts.yml` unmanaged while `config.yml` is declared.

**Why.** Three ownership models are now in play — read-only store symlink,
converge-copy (D2), and machine-local (D9/D10) — and the deciding question
is not how important the file is, it is who writes it. A symlink to the
store makes the program's own writes fail; converge-copy makes them silently
vanish at the next switch. Karabiner earns converge-copy because the config
has not changed in years and the GUI is the only writer; a harness that
rewrites settings whenever a model or theme is picked would be fighting the
tool for no gain.

**Revisit when.** The file stops churning (then converge-copy), or the tool
grows a split between declared and runtime state.

## D14 — Packages nixpkgs lacks are written as upstreamable derivations *(2026-08-20)*

**Decision.** A package nixpkgs does not carry (first: `kube-fzf`) gets a
normal nixpkgs-shaped expression under `packages/`, pinned with
`fetchFromGitHub` + hash, exposed as `packages.${system}.<name>` and pulled
into modules with `callPackage`. Deliberately *not* the D11 pattern: flake
inputs are for sources whose updates we want to ride, `packages/` is for
things whose destination is a nixpkgs PR — the file should already be
`pkgs/by-name/ku/kube-fzf/package.nix` with nothing but the path changed.

**Why.** The two cases pull in opposite directions. yegappan/lsp is alive and
defines the editing experience, so `just update vim9-lsp` is the point;
kube-fzf's last commit is 2023-09 and there is nothing to track, so a flake
input would add lock churn plus a rev that has to be translated back into a
`fetchFromGitHub` block at upstreaming time. Writing the derivation in its
final shape means the PR is a file move and the local copy is the test.

**Revisit when.** The package lands in nixpkgs (then delete the file and the
`callPackage`), or a `packages/` entry starts needing head-tracking — that is
a D11 case wearing the wrong hat.

## D15 — GNU userland, unprefixed *(2026-08-20)*

**Decision.** `coreutils`, `findutils`, `gnused`, `gnugrep`, `gawk`,
`gnutar`, `diffutils` and `gnumake` go into `home.packages` under their
plain names, so `ls`, `sed`, `find`, `awk`, `grep`, `tar`, `make` resolve to
GNU in any interactive shell and anything it spawns. No `g`-prefix, no
`gnubin`-style opt-in directory. `uutils-coreutils` rejected — a Rust
reimplementation buys nothing here and adds compatibility unknowns.

**Why.** The work is GKE, helm and CI — Linux and GNU end to end — and the
BSD/GNU differences are binary rather than gradual: `sed -i` versus
`sed -i ''`, `date -d` versus `date -v`, `stat -c` versus `stat -f`, plus
`find -printf`, `xargs -r`, `grep -P` and `sort -h` simply absent. The
failure modes are asymmetric, which decides it: GNU tools fed a BSD idiom
error loudly, while BSD tools fed a GNU idiom copied from Linux docs produce
wrong output silently. Staying on BSD meant keeping the quieter failure.
Two tools macOS has no equivalent for — `timeout` and `realpath` — come
along free, and `make` jumps from 3.81 (2006) to 4.4.

**Scope and cost.** Only the user profile changes; the system stays BSD, so
launchd jobs and absolute `/usr/bin/…` calls are unaffected — a script that
works in the shell can still differ under launchd. One real breakage,
handled in the same change: `ls -G` is colour on BSD and `--no-group` on
GNU, so `modules/home/bash` now aliases `ls --color=auto`. `findutils` also
shadows macOS `locate`, whose database GNU `updatedb` does not maintain.

*2026-12-04:* coreutils 9.12 (nixpkgs 26.11) installs `arch` on macOS too,
and GNU's only prints the machine name, so it would have broken
`arch -x86_64 …`, macOS's way to run a command under Rosetta. On macOS the
profile takes coreutils without `bin/arch`, which leaves `/usr/bin/arch`.

**Revisit when.** Something outside the shell turns out to depend on BSD
behaviour — reverting is deleting one module.

## D16 — Homebrew is the appliance tier: casks only, self-updating only *(2026-08-20)*

**Decision.** `homebrew.casks` carries GUI applications that update
themselves; everything else comes from nixpkgs. A cask is admitted only if
`brew info --json=v2` reports `auto_updates: true` — a cask that does not
self-update is a frozen copy either way, and nix at least moves it on a
deliberate `nix flake update`. No formulae, no taps, no `masApps`.
`onActivation` is `autoUpdate = false`, `upgrade = false`, `cleanup = "none"`.
nix-homebrew owns the installation, so Homebrew itself is declared too.

**Why.** Three properties keep these apps out of the store, and none of them
is about the package manager. TCC grants and code-signature checks key on the
real `/Applications` path, so 1Password's browser integration and Karabiner's
Input Monitoring break when the bundle moves; the apps ship their own
updaters, which cannot write to a read-only store; and a browser is the last
thing that should sit at whatever version a flake was locked to. The
admission rule falls out of that — self-updating is the *reason* to use a
cask, so a cask that does not self-update has no argument left.

**Scope and cost.** nix-darwin only renders a Brewfile and shells out to
`brew bundle`; it does not install Homebrew, and nothing brew installs is a
store path. So: no rollback (`--rollback` restores the Brewfile, not the
software), no GC, no offline switch, no dedupe against `home.packages`.
Declared versions are meaningless by construction — the Brewfile is a list of
names, brew's recorded version goes stale as each app updates itself, and
`--upgrade` skips `auto_updates` casks anyway (only `--greedy` reaches them).
`autoUpdate` stays off so a switch never depends on what the tap says today.

**On `cleanup`.** `"uninstall"` is on: it is the only drift detector
available here, and without it deleting a line from this file does nothing on
a machine that already has the package. Two limits to remember: it sees only
brew's own receipts, so manually installed apps (Docker, Rancher Desktop) are
invisible to it, and it aborts outright — cleaning nothing — if any installed
formula comes from a tap that is no longer present, which under
`mutableTaps = false` means every third-party formula must be uninstalled by
hand first.

**Why not `"zap"`.** Zap additionally runs each cask's own zap stanza, which
deletes configuration rather than binaries, and those stanzas are written
without knowledge of this setup: `1password-cli`'s trashes `~/.config/op` —
the config and session of the `op` that now comes from nixpkgs (D18). Zap
becomes the better detector once no cask on the machine shares a path with
something declared, and `brew bundle cleanup` without `--force` is the check:
it prints every uninstall and every zap target and changes nothing.

**Why nix-homebrew.** Homebrew cannot be a nix package — it is a
self-modifying git checkout that owns a prefix and writes Cellar, Caskroom
and receipts into it at runtime, so a read-only store path cannot host it.
nixpkgs accordingly has no `brew`. nix-homebrew does not package it either:
it clones `Homebrew/brew` from a flake input into the prefix, which pins
brew's own version in `flake.lock` and moves it on `nix flake update`. That
buys the one thing nothing else can — a fresh machine with no curl-bash step
— and it supplies Ruby from nixpkgs instead of brew's portable download.
The cost is an input outside the release train, and `autoMigrate` on any
machine that already has a prefix. Rejected first on the strength of the tap
argument, which turned out to be the wrong axis; the install step was always
the real question. `enableRosetta = false`.

**Taps are structurally impossible, not merely undeclared.**
`mutableTaps = false` with nothing declared makes nix-homebrew point
`$HOMEBREW_LIBRARY/Taps` at an empty store path, so `brew tap` cannot write —
the same class of guarantee as the store being read-only, rather than a rule
that has to be remembered. It also exports `HOMEBREW_NO_AUTO_UPDATE=1`, which
closes a real gap: `onActivation.autoUpdate = false` governs the switch only,
so a manual `brew install` could still pull an update. The API path is
unaffected, because `HOMEBREW_NO_INSTALL_FROM_API` is set only when
`homebrew/homebrew-core` is declared — verified in the built launcher, which
carries `NO_AUTO_UPDATE` and not `NO_INSTALL_FROM_API`.

What this costs is trying a tapped tool by hand. Little, now that `nix shell
nixpkgs#foo` is the ad-hoc path and leaves nothing behind, and all twelve taps
this machine carried were CLI tools of the kind that now come from nixpkgs. A
tap that is genuinely needed is a flake input plus a `taps` entry plus a
`trust.taps` entry — the correct declarative outcome anyway.

**Migration gotcha.** `autoMigrate` deletes only the git-*tracked* files of
the brew checkout; Cellar, Caskroom, bin and `Library/Taps` are ignored state
and survive. So taps are not cleared by adoption, and because `is_occupied`
fires on existence rather than contents, even an emptied `Library/Taps`
directory aborts activation under `mutableTaps = false`. It has to be removed
outright — nix-homebrew's own CI does exactly that before its declarative-tap
test.

**On brew as a throwaway.** Considered and rejected: install the casks at
activation and discard brew afterwards. It does not work, because brew's
memory of what is installed *is* the prefix. Discard it and the next switch
tries to install Chrome again, and `brew install --cask` aborts when the app
already exists at its `/Applications` path — so every switch after the first
would fail. Uninstall and upgrade stanzas live there too. The honest version
of that idea is to drop the declaration and list the three apps in
`BOOTSTRAP.md` by hand, which trades the reproducible list for nothing but
one fewer input.

**On third-party taps.** Losing them costs nothing because they had already
stopped working: Homebrew 6.0 enables `HOMEBREW_REQUIRE_TAP_TRUST`, under
which an untrusted tap will not load and aborts the switch that needs it.

**Brew goes last on `PATH`, and its shell integration is off.**
`nix-homebrew.enableBashIntegration` is `true` by default and injects
`eval "$(brew shellenv)"` into interactive shell init, which *prepends*
`/opt/homebrew/bin` — putting brew ahead of the nix profile and silently
shadowing every tool both sides provide. The prefix is appended explicitly in
`modules/home/bash` instead. Nothing is lost: the `HOMEBREW_*` variables brew
computes from its own location, and `MANPATH`/`INFOPATH` only matter for
formulae, of which there are none.

**Revisit when.** An app we want stops self-updating — then it belongs in
nixpkgs, not here.

*2026-11-17:* Brew's git is named to it. Homebrew 7 checks for a git ≥ 2.30
at the top of every command and, finding none, runs `brew install git` before
doing what it was asked — the formula, `gettext` and `pcre2`, on a machine
that is meant to carry no formulae. It looks in three places only:
`$HOMEBREW_PREFIX/opt/git`, `$(xcode-select -p)/usr/bin/git` and
`$HOMEBREW_GIT_PATH`. `PATH` is not one of them, so the `gitMinimal`
nix-homebrew puts there goes unseen. The work hosts have the Command Line
Tools and never noticed; `personal`'s switch installed git ahead of the first
cask, which is what a machine without them does, and `cleanup = "uninstall"`
leaves the next switch to repeat it.
`nix-homebrew.extraEnv.HOMEBREW_GIT_PATH` now points at that same
`gitMinimal`. Brew consults the variable last, so a machine with the CLT
keeps using theirs, and no host needs the CLT for brew's sake. The "does not
support Nix-managed installations" line printed beside it is unrelated: a
support-tier notice brew attaches to every install under nix-homebrew,
non-fatal and not configurable.

## D17 — Employer-specific tooling is its own module *(2026-08-20)*

**Decision.** Tools that exist only because of the employer's platform
choices live in `modules/home/work.nix` (first: `spacectl`, `spicedb`), not
in `pkgs.nix` or a topic module. Applications in the same category — Slack —
are a `BOOTSTRAP.md` line rather than a cask.

**Why.** These modules are consumed by other flakes (D8), and the personal
machine has no Spacelift stack and no reason to install a permissions
database. Mixing them into `pkgs.nix` would make the shared staples list
untakeable as a whole. The split also survives a job change as a single
file deletion.

**Why Slack is not a cask.** It is the one app in the set whose presence is
entirely a function of employment, and it needs an interactive login on a
company workspace before it does anything — so declaring it saves nothing a
bootstrap line does not, and it would put a company dependency in the
system layer that a consumer of these modules cannot decline.

**Revisit when.** The list grows past a handful, or a second employer-shaped
context appears — then it wants a directory and a naming scheme, not one file.

## D18 — Unfree packages by name, never by blanket *(2026-08-20)*

**Decision.** `nixpkgs.config.allowUnfreePredicate` matches an explicit list
of package names, declared in `hosts/work.nix` next to the module whose
packages need it.
`allowUnfree = true` is not used, and `NIXPKGS_ALLOW_UNFREE` is not the
mechanism. First and only entry: `1password-cli`.

**Why.** Unfree is not one property — it spans "vendor binary, freely
redistributable" and "licence forbids redistribution", and the difference
matters on a public repo. A blanket flag decides all future cases in advance
and silently; a list makes each one a diff with a comment next to it. The
cost is one line per package, paid at the moment there is a reason to think
about it.

**Where it lives.** The system layer, and not by choice: nix-darwin and
home-manager are separate `evalModules` calls, and `useGlobalPkgs = true`
drops HM's `nixpkgs.*` module entirely (`useNixpkgsModule = !useGlobalPkgs`),
so `nixpkgs.config` is not an option a home module can set. Given that, the
predicate sits in `hosts/work.nix` alongside the `home-manager.users.alex`
import that pulls in the package — the closest the two layers can get. A
consumer taking `homeModules.work` from elsewhere needs their own predicate;
the README says so.

**On `op` specifically.** The `1password-cli` cask is not `auto_updates`, so
it fails D16. nixpkgs extracts AgileBits' own `op` from their signed pkg and
sets `dontStrip` on darwin, so the signature survives relocation into the
store — verified: identifier `com.1password.op`, team `2BUA8C4S2C`,
`codesign -v` clean. That is what the desktop app checks before allowing
biometric unlock, so the integration is unaffected by where the binary sits.
The version lag against the cask (2.34.0 vs 2.39.0) is the price of a pinned
tool that moves on a deliberate `nix flake update`.

**Revisit when.** An entry turns out to be redistribution-restricted in a way
that matters for a public repo, or the list grows past the point where one
comment each is readable.

*2026-09-20:* The predicate moved with the rest of the employer's
configuration into `modules/darwin/work.nix`, beside the `sharedModules`
line that imports `homeModules.work` — the same adjacency, one file over;
both work hosts get it by importing that module (D25).

## D19 — The ssh agent is the password manager's, one per machine *(2026-08-20)*

**Decision.** Private ssh keys live in a password manager and are reached
through its agent socket rather than as files on disk. `work` uses 1Password,
named by `IdentityAgent` under `Host *` in `modules/home/work.nix` — the
company's manager, so it sits with the rest of the employer-coupled config
(D17). The personal machine gets Bitwarden the same way when it is ported.
Keys already on disk stay until each is re-created in a vault.

**Why `IdentityAgent` and not `SSH_AUTH_SOCK`.** The directive is per-host, so
a second manager is a named block rather than a fight over one inherited
environment variable, and macOS' own launchd agent stays the default for
anything not named. `Host *` says the quiet part: a machine has one of these.

**The value has to carry its own quotes.** The socket path contains a space
and home-manager renders directives verbatim. Unquoted, ssh does not skip the
line — it rejects the entire config file (`extra arguments at end of line`,
then `terminating`), so every ssh on the machine breaks at once. A socket that
does not exist yet is the benign case: a warning, then fall-through to the
on-disk keys.

**Signing is a different mechanism, not a second host.** `gpg.format = ssh`
makes git shell out to `ssh-keygen -Y sign`, which reads `SSH_AUTH_SOCK` and
never parses `ssh_config` — so `IdentityAgent` cannot scope it. 1Password's
answer is `op-ssh-sign` in the app bundle, pointed at by `gpg.ssh.program`,
which bypasses the agent entirely. Nothing is configured yet: commits from
this repo carry the personal identity, so the signing key belongs in the
personal manager and lands with Bitwarden.

**Bookmarked hosts are delegated, not described.** 1Password generates
`~/.ssh/1Password/config` from a host-URL field on each key item — a
`Match Host … User …` block per bookmark that pins `IdentityFile` to that
key's public half under `IdentitiesOnly`, which is the real answer to a
server's six-attempt limit. The repo declares the `Include` and nothing else.
Describing those blocks here instead would copy vault contents into a public
repo and go stale on every key change. The cost is that the pinning is
machine-local state: on a machine where the bookmarks have not been recreated
the `Include` resolves to nothing and ssh goes back to offering every key.
Graceful, but not a guarantee the flake can make.

*2026-09-17:* Bitwarden lands on `personal` as decided: the desktop app from
its cask, the `Host *` `IdentityAgent` in `modules/home/personal.nix` at the
direct-download build's socket. The browser extension follows the manager per
host — `modules/darwin/chrome.nix` carries the manager-neutral baseline, and
each host adds its extension to `ExtensionInstallForcelist` in the same
domain; the definitions merge, and a clash on one key would fail the eval.
Signing waits for a key that exists in the vault (PLAN.md backlog).

*2026-09-20:* The extension is a hand install from the Web Store, on both
hosts; the `ExtensionInstallForcelist` lines are gone. Chrome's macOS loader
takes a key as Mandatory only when macOS reports it forced, which only a
managed preference — an MDM or a configuration profile — is; a plist written
by `defaults` lands at the Recommended level, and the force-install list is
read from the managed store alone, so the policy showed on `chrome://policy`
and installed nothing. `work` never noticed: its 1Password extension was a
hand install all along, as Chrome's own record says. A configuration profile
would make it mandatory, but it can only be installed through System Settings
by hand, a second mechanism for the same domain to save one click. The other
keys stay: at the Recommended level they are defaults, not locks.

**Revisit when.** Two managers hold keys on one machine — then `Host *`
becomes the personal default and work hosts get named blocks.

## D20 — Runtime secrets are `op://` references, resolved per command *(2026-08-21)*

**Decision.** A credential a tool needs at runtime lives in 1Password. The
repo declares a reference file — `NAME=op://vault/item/field` lines — and the
tool runs under `op run`, which resolves them into that one process's
environment. Nothing is exported into the shell and nothing lands on disk.
First instance: `spacectl`, wired in `modules/home/work.nix`.

**Why not the shell profile.** An export in `~/.bashrc.local` puts the
credential in *every* shell, so every process started from one inherits it —
the editor, the package manager, the agent. `op run` narrows that to one
command for its lifetime. The reference file is not a secret, it is a path,
which is the property that lets the whole arrangement be declared in a public
repo.

**Shape.** An alias rather than a wrapper script. The real binary stays
reachable as `command spacectl`, and `op run` authorizes interactively — not
something to do silently inside someone else's script. The cost is that
aliases only cover interactive shells; a script that needs the credentials
says `op run` itself.

**A long-lived interactive tool reads instead of runs.** `op run` stays alive
as the tool's parent, so the foreground process is `op` — tmux names the
window after it — and masking pipes the tool's output through `op`, so a TUI
finds no terminal. For such a tool the shape is a shell function: `op read`
the reference into a function-local variable and hand it to the binary as a
one-command assignment. Still never exported, never on disk; the shell holds
the value only while the function runs. Instance: `claude` on the work hosts,
with `CLAUDE_CODE_OAUTH_TOKEN` — inherited by every command the agent runs,
which is the point, it is the agent's own credential.

**The reference file is a store path**, named directly rather than linked
into `$HOME`. There is nothing in it to protect, and `home.file` would have
put the same bytes in the world-readable store anyway — it links store paths
into the home directory, it does not copy. Naming the path drops a managed
dotfile and a `$HOME` expansion that happened at alias-use time, and ties the
references to the generation that declared them.

**Where the boundary is.** Machine-local values that are not secrets — the IT
cert exports — stay in `~/.bashrc.local` (D10). Deploy-time secrets for a
server or VM are sops-nix's job once one exists. `op run` is for interactive,
per-command use by a human at an unlocked vault.

*2026-11-19:* `claude` no longer takes a token this way. The premise above
was wrong: Claude Code does not hand `CLAUDE_CODE_OAUTH_TOKEN` to the commands
it runs (measured — the variable is in the claude process and absent from a
tool's shell), so the token only chose the login, and the login it chose is
inference-only: a session under it has none of the claude.ai connectors.
Sessions now use the native login in the keychain. The token stays for test
runs, which is what it was issued for, and a session's remaining credential
reaches it another way (D35). `spacectl` is unchanged and is still the shape
for a credential worth an approval.

**Revisit when.** A tool wants a credential file rather than environment
variables, which is `op inject` against a template; or a non-interactive
context needs the values, which means a service account rather than the
desktop app.

## D21 — The local resolver filters; the tunnel outranks it by design *(2026-08-21)*

**Decision.** DNS filtering runs as local daemons that `networking.dns`
points the machine at. On a host with a SASE tunnel that is not a compromise
to route around: the agent writes DNS into the *dynamic* SystemConfiguration
store for the Wi-Fi service, which masks the *persistent* store
`networksetup` writes. Measured both ways on `work` — with the tunnel up a
per-service setting never appears; with it down the same setting takes effect
immediately. So the stack filters off-tunnel and the corporate resolver
answers on-tunnel, with no conditional logic anywhere. Nothing leaks to the
local network either way: the tunnel installs routes covering public space, so
even a local resolver's recursion egresses at the SASE PoP.

**Port 53 is not freely available on macOS.** mDNSResponder holds `*:53` on
UDP and TCP on every Mac and is SIP-protected. Binding a specific address over
a wildcard bind succeeds only if the *second* socket sets `SO_REUSEADDR`; what
the first socket did is irrelevant. dnsmasq, unbound, AdGuardHome and dnsproxy
set it. **blocky does not** — it fails `address already in use`, and on every
address, not just `127.0.0.1`, because the incumbent bind is a wildcard. Hence
dnsmasq in front doing nothing but forwarding. `SO_REUSEPORT` would also
satisfy the bind and must not be used: it lets a second process bind the
identical address:port, which is a query-theft vector.

**Why blocky behind it rather than one daemon.** It fetches and refreshes its
own lists, so no blocklist hash lands in the repo to go stale daily, and its
config is read-only — a store path. Each alternative fails one of those.
unbound's RPZ works (verified against hagezi's 12 MB, 447k-line zone) but
nixpkgs' unbound has no libcurl, so `rpz: url:` cannot self-fetch. dnsmasq
reads lists from config at startup only. AdGuardHome rewrites its own YAML at
runtime, so it cannot take a store path at all. Memory is the other axis, and it is the
one argument against this shape: hagezi `pro` costs 90 MB under blocky against
312 MB under unbound RPZ, and full `tif` takes the daemon to 588 MB. Hence
`tif.medium` — 405k entries and 174 MB against full tif's 2.14M and 588 MB.
tif is threat intelligence, not ads: malware, phishing, scams, cryptojacking.
It contributes nothing to ad blocking, so the long tail the full feed buys is
not worth 500 MB on a laptop, and hagezi's mini/medium cuts drop the
lowest-confidence feeds rather than a random slice.

**The list has to be `pro.plus`, not `pro`.** `pro` leaves the parent zones of
the biggest ad networks unwildcarded — it carries 108 `doubleclick.net` lines,
all specific regional subdomains, so `doubleclick.net` and `ad.doubleclick.net`
resolve. Blocking everything around them changes almost nothing on a real page,
which is what "the stack works but ads still load" turned out to be. `pro.plus`
wildcards `doubleclick.net` and `googlesyndication.com` for 248k entries
against `pro`'s 224k. It also wildcards `googletagmanager.com`, which hagezi
exclude from `pro` because that zone breaks consent banners and in-page
behaviour; it is allowed back as `*.googletagmanager.com`, wildcard because a
bare domain in an allowlist matches only itself and sites load `gtm.js` from
`www`. `amazon-adsystem.com` is in neither list. No list reaches same-origin
ads, which is the standing argument for uBO.

**`connectIPVersion: v4` is not optional here.** There is no IPv6 default route
off-tunnel, and blocky resolves a list host itself and then dials the address
it picked, so Go's Happy Eyeballs fallback never runs: an AAAA answer for
codeberg.org fails all five download attempts. With `loading.strategy: fast`
that is silent — the daemon serves unfiltered and looks healthy.

**unbound is there for recursion, not blocking.** Full recursion is viable
here and was verified, `module-config: "respip iterator"` with no forwarder
resolving correctly through the tunnel; root and authoritative servers both
answer on outbound UDP/53. It sits on **5335, not 5353** — that port is
Bonjour, and mDNSResponder owns it. Its DoT sibling is second in blocky's
`strategy: strict` group for networks that do drop outbound 53.

**launchd has no ordering.** No `after`/`requires` equivalent exists, so the
stack must tolerate starting in any order: blocky's `startVerifyUpstream`
stays false (its default), `KeepAlive` handles the rest, and anything that
exits inside 10 s is throttled to a 10 s respawn. Observed working as intended
— started against a dead unbound, blocky logs `initial resolver test failed`
and serves anyway. nix-darwin also wraps every daemon in
`wait4path /nix/store`, so the store volume being late at boot is handled.

**`strategy: strict` fails over on more than a timeout.** Verified by killing
unbound mid-session: blocky answered from `tcp-tls:dns.quad9.net` on a
connection refusal, so the DoT sibling is a real fallback and not just a
slow-path one. DNSSEC survives the hop — unbound validates, and
`dnssec-failed.org` still SERVFAILs through the full chain, though the `ad`
flag does not propagate past blocky, so downstream clients cannot see it.

**Switching while the tunnel owns DNS leaves the stack orphaned.**
`networksetup -setdnsservers` writes `preferences.plist` for every named
service, but for the *primary* service, while a NEPacketTunnelProvider owns
DNS, the live `Setup:/Network/Service/<id>/DNS` key never materialises — and
disconnecting does not repopulate it. The inactive services take the write
normally, so three of four look correct. The result is every daemon running,
`dig @127.0.0.1` blocking correctly, and the machine resolving through DHCP.
Repair is a forced transition — `just dns-dhcp && just dns-local`, because
re-writing the value already on disk notifies nothing. It survives tunnel
cycles afterwards. `just dns-status` prints persisted, live, effective and each
hop side by side, because `networksetup -getdnsservers` reads the file and
`scutil --dns` reads the live store, and this failure is exactly the two
disagreeing.

**Chrome honours the stack.** Listed as untested when scoped resolvers were
rejected; settled by `BuiltInDnsClientEnabled = false`, which puts Chrome on
`getaddrinfo`. Verified through that path rather than through Chrome:
`dscacheutil` returns no addresses and `curl` fails to resolve a blocked
domain, while a control resolves.

**Rejected: scoped resolvers.** `/etc/resolver/<domain>` files do outrank the
tunnel — mDNSResponder selects by longest-suffix match, so a domain-scoped
resolver beats any default one — and they accept a `port` line, which would
sidestep the port-53 problem too. Rejected because there is no catch-all: you
enumerate TLDs, everything unlisted is silently unfiltered, and two resolvers
each owning an arbitrary half of the namespace means every future DNS oddity
on the machine starts with "which one answered?". Whether Chrome's own
resolver honours them at all is untested.

**Rejected: browser DoH against a local endpoint.** blocky can serve DoH and
browsers can be pointed at it by policy, which would work with the tunnel up.
It needs a certificate the browsers trust, and that breaks principle 5: a TLS
private key cannot live in the world-readable store, so it would have to be
generated at activation into root-owned mutable state. `add-trusted-cert` is
also a trust-store mutation nix cannot roll back, and a local root CA lets
anything that reads that key mint certificates the browsers accept for any
site. Kept in reserve only if every other path closes.

**Revisit when.** blocky gains a `ports.reuseAddr` flag — then dnsmasq is
deleted and blocky takes 53 directly. The upstream shape is already set by the
merged IP_FREEBIND PR (#2078): opt-in, default off, platform-gated, sockets
pre-created with a `net.ListenConfig{Control}` hook and served through
`ActivateAndServe`. Gating matters rather than being merely polite — on Linux
`SO_REUSEADDR` *does* permit two sockets on the identical UDP address:port,
which is why `SO_REUSEPORT` acquired a UID check.

## D22 — The dev VM: lima owns the shape, this repo owns the OS, the machine owns the keys *(2026-08-30)*

**Decision.** The development VM is a lima instance whose guest is a NixOS
system declared here under `nixosConfigurations`. lima's remit stops at the
outer shape — vmType, cpus, memory, disks, mounts, forwarded ports, the seed
image — expressed in a template this repo generates at
`/etc/devvm/lima.yaml`. Everything from the bootloader up is
`modules/nixos/devvm`, moved by `nixos-rebuild`. The guest is a product: the
flake exports two role sets, `devvm` with everything and `devvm-builder`,
independent of any Mac and rebuilt from inside. A Mac names the one it runs in
`devvm.guest`, declares what only it knows — sizing, disks, the port, the
shared directory, its own shims — and reads everything that has to agree with
the guest from that configuration: the roles to serve, the builder account, the
state disk's name, where the kubeconfig appears. The guest's hostname is its
attribute, so `nixos-rebuild --flake .` aimed at the guest finds it without
being told.

**Why a guest config and not a provisioned image.** The premise of the repo is
that nothing on the machine is opaque, and a VM provisioned by shell scripts at
first boot is the largest opaque thing that could be added to it. Declaring the
guest costs one flake output and buys the same rebuild-and-diff loop the host
already has. It also makes the roles separable, which is the point below.

**Three roles, separately enabled.** `devvm.builder`, `devvm.containers`,
`devvm.cluster`. They do not have to travel together: a machine that wants only
an `aarch64-linux` builder picks `devvm-builder`, gets sshd and nothing else,
and in particular gets no host mount at all — nix ships sources into the store over ssh, so a
builder-only guest sees none of the host filesystem. Sharing a directory is a
property of the containers role, not of the VM.

**Keys are per-machine local state, never in the repo and never in the store.**
`nix.linux-builder` cannot be adopted as-is: nixpkgs commits the guest's *host
private key*, so every builder on earth shares one identity, and `run-builder`
runs `nix-store --add` over the whole key directory, landing the *client
private key* in the world-readable store with permissions canonicalised to 444.
Both are against principle 5. Instead the host generates
`/etc/nix/devvm_ed25519` at activation when absent (0600, root — the nix
*daemon* is the ssh client, so nothing in `~/.ssh` is visible to it), the guest
generates its own host key on first boot onto the state disk, and
`devvm-adopt` exchanges the two public halves. That is the one step that cannot
be declarative, and it is idempotent.

**Which is why the pin is `known_hosts` and not `publicHostKey`.** Upstream can
name the guest's public host key in `nix.buildMachines` at build time precisely
*because* it ships one committed identity for every builder. A guest that makes
its own cannot be pinned at build time, so `/etc/nix/devvm_known_hosts` carries
the pin, keyed on a `HostKeyAlias` — `known_hosts` is otherwise keyed on
host:port, and every VM ever run on this machine lives somewhere on localhost.
`StrictHostKeyChecking yes` makes an unknown key a failure rather than a prompt
no daemon can answer.

**Bootstrap is a seed, not a build.** nixos-lima publishes digest-pinned qcow2
release assets, so the first instance boots with no Linux builder on the host at
all and the first `nixos-rebuild` inside it replaces the whole system. The
digest in `modules/darwin/devvm.nix` is provenance for that seed (D5) and does
*not* move when the flake input is bumped; it is read once, at instance
creation.

**The cluster reaches kubectl through `KUBECONFIG`, never through
`~/.kube/config`.** lima copies the guest's kubeconfig out while the VM runs and
deletes it on stop; the Mac sets `KUBECONFIG` to its own file first and that
copy second, and kubectl, k9s and kubectx merge the list. Merging the file *into*
`~/.kube/config` was rejected: k3s names everything `default`, so a merge
collides, and an entry that outlives the VM hangs on a dead port where a missing
file fails at once. The guest therefore publishes the file under its own
hostname, which is also the context's name.

**Two consequences worth knowing before touching the guest.**
`users.mutableUsers = true` is mandatory, not stylistic: lima creates its user
imperatively on every boot, and a rebuild without it deletes that user and the
`limactl shell` access along with it. And `services.openssh.authorizedKeysFiles`
must be *added to*, never replaced — the module's own
`/etc/ssh/authorized_keys.d/%u` is where lima writes its user's key.

*2026-09-17:* `devvm.nestedVirtualization`, on by default, sets lima's key of
the same name and adds `kvm` to the builder's advertised features. Apple
Virtualization nests from M3 on, and only then does the guest have `/dev/kvm`
— which `runInLinuxVM`, and every disk-image build through it, require. The
feature is advertised only where it is true: nix schedules by the machines
file, the guest's daemon detects the device on its own, and a promise the
guest cannot keep fails the build there instead of refusing it here. `work`
opts out on its M1; the default is on because the next machine will not.

*2026-09-20:* `ssh.overVsock = false` in the template. lima 2.x forwards the
ssh port to a vz guest over vsock by default, where the guest's sshd is
systemd's socket-activated `sshd-vsock.socket`: one service instance per
connection, 64 at most. lima's forwarder (`tcpproxy`) closes nothing until both
directions have ended, and passes EOF on only by half-closing, which the vz
vsock connection cannot do — so the instance serving a connection the Mac has
closed lives until the guest writes and the write fails, which an idle sshd
never does. Nix opens one connection per remote derivation and closes it when
the derivation is done; the 65th remote build of a boot found the socket full,
nix read the refusal as "failed to start SSH connection", disabled the builder
for the rest of that build and declined everything after it, while
`limactl shell` kept working over lima's one multiplexed connection. Over the
virtual network the guest's ordinary sshd serves the port, a closed socket is
a FIN, and the session ends. The key comes back out when lima's vz connection
learns to half-close, or its forwarder closes the peer when one side ends.

*2026-09-20, later:* `kvm` is advertised whether or not the guest has
`/dev/kvm`, and `nestedVirtualization` defaults to off. The 09-17 premise was
wrong: the guest is NixOS, whose nix module declares `kvm` in
`system-features` unconditionally, so its daemon never refuses such a build.
Nix binds `/dev/kvm` into the sandbox when it exists and warns when it does
not, and `runInLinuxVM` starts qemu with `accel=kvm:tcg`, which falls back to
emulation — exactly what nix-darwin's linux-builder does, and how it built a
disk image in minutes. With nesting on, that same image VM ran for over
twenty minutes without finishing. This was initially attributed to nested
virtualization overhead; the reproduction below supersedes that diagnosis.

*2026-09-22:* Re-enabled nesting on the M4 Pro to investigate. With macOS
15.8, lima 2.1.3, an outer Linux 6.18.52, QEMU 10.2.4 and an inner Linux
6.18.53, a small `runInLinuxVM` build passed under forced TCG in 33 seconds.
Individual KVM runs could finish in 14–19 seconds, but other runs hung or
reported `synchronous external abort`, sometimes followed by
`Kernel panic - not syncing: Attempted to kill init!`. Two concurrent KVM
builds reproduced the failure; preallocating RAM did not cure it, nor did
disabling pointer authentication in a separate test. Booting a temporary
guest generation with Linux 7.2.7 also failed the concurrent test, including
single-vCPU guests and guests pinned to disjoint sets of outer CPUs. These
are nested guest boot/runtime faults, not evidence that TCG is inherently
faster at building images. The component responsible is not yet isolated.

`just devvm-kvm-check` now exercises two concurrent VM-backed builds with
KVM required, and `just devvm-kvm-check tcg` forces emulation as a control.
Each invocation changes the derivations to avoid cached successes, bounds
each QEMU run, and captures serial output with carriage returns removed:
the remote Nix logger otherwise showed blank lines in place of kernel
diagnostics. Keep nesting off until the KVM reproducer passes reliably on
the intended host; `kvm` remains advertised for Nix's TCG-compatible image
builds. A passing single boot is insufficient.

*2026-09-22, SSH transport measurement:* Keep `ssh.overVsock = false` as a
low-priority performance tradeoff. On the M4 Pro, macOS 15.8, Lima 2.1.3,
Linux 6.18.52 guest (6 CPUs, 8 GiB), measured TCP, then vsock, then TCP again,
restoring the exact instance YAML afterwards. SSH compression was off,
using Lima's AES-preferring SSH configuration and its normal login user.
The builder uses the same port and cipher preference; these are transport
microbenchmarks, not timings of complete Nix builds.

| Measurement (median) | TCP before / after | vsock |
|---|---|---|
| Fresh SSH connection running `true`, 10 samples | 76 / 121 ms | 124 ms |
| `true` over a dedicated ControlMaster, 10 samples | 9.9 / 9.5 ms | 9.5 ms |
| Small echo round trip in an existing SSH channel, 200 samples | 248 / 231 µs | 220 µs |
| Guest → Mac, 512 MiB, 5 samples | 1.487 / 1.445 s | 1.328 s |
| Mac → guest, 512 MiB, 5 samples | 1.601 / 1.550 s | 1.106 s |

Bulk tests used fresh SSH connections with `dd`, `/dev/zero` and `/dev/null`
to exclude disk speed: guest `dd if=/dev/zero bs=1M count=512 status=none`
for downloads, `dd of=/dev/null bs=1M count=512 iflag=fullblock status=none`
for uploads. Vsock improved throughput about 9–12% down and 40–45% up;
the observed time saving scales to about 0.25–0.3 s/GiB down and 0.9–1 s/GiB
up. Startup varied between boots and showed no vsock advantage. This setting
does not change virtiofs mounts or the guest agent's existing vsock transport.

Clean SSH exits did not leak in this test. Killing three authenticated host
SSH clients, each with a silent remote `sleep 120`, left `NConnections=4`
after two seconds: Lima's master plus all three abandoned connections.
Restarting with TCP restored `NConnections=0`. The leak therefore remains
reproducible independently of Nix.

The installed and inspected upstream Lima `vsock_forwarder.go` were identical.
The [VZ connection wrapper](https://github.com/Code-Hex/vz/blob/v3.7.1/socket.go)
exposes `Close` but not `CloseRead`/`CloseWrite`. A candidate upstream fix is
to propagate half-closes through that wrapper, verifying both abandoned
connection cleanup and replies sent after client EOF. That path is untested;
do not assume Apple cannot support it merely because the wrapper omits it.
Guest `ClientAliveInterval`/`ClientAliveCountMax` could bound abandoned-session
lifetime, but would need testing and would still permit bursts to exhaust the
64 slots. Neither workaround is worth carrying for the measured gain today.
Revisit if SSH transfer time becomes significant or upstream fixes cleanup.

*2026-11-18:* Neither lima unit restarts at a switch, and the guest agent has
k3s's `kubectl` on its PATH. Two faults in how ports reach the Mac, found
together when the cluster got its first service meant to be reached from it.

The first had been live since 2026-11-06. nixos-lima sets
`restartIfChanged = true` on `lima-init`, the guest agent requires it, and a
nixpkgs bump changes the store paths in both units' text, so every rebuild
after `just update` restarted the agent. lima 2.1.3's host agent survives that
badly: it opens a new gRPC client and closes the old one, but each
port-forward listener keeps the client it was created with, and the
restarted agent reports the same ports the host already listens on, so no
listener is replaced. (The restart of 2026-10-13 healed itself by timing
alone: k3s was still down when the agent came back, so its ports left and
returned.) Every forwarded port then accepts and resets —
`grpc: the client connection is closing` in `ha.stderr.log` — until the
instance restarts (lima-vm/lima#5557, fixed in 2.3.0; the release train
carries 2.1.3). The API on 6443 was dead from the Mac for twelve days and
nothing said so: ssh has a forward of its own, so the builder, `limactl shell`
and the nerdctl wrappers never noticed, and `devvm-status` reported only "api
unreachable". Fixed in the guest rather than by carrying a newer lima outside
the train (D6): `restartIfChanged = false` on both units, forced on
`lima-init`. Nothing is lost, because the agent's binary lives on the cidata
volume and changes only at a VM start, and the one thing a switch needs from
`lima-init` — the share — the guest's `devvm-mounts` activation already does.
The cost is that a change to either unit lands at the next VM restart, which
DEVVM.md's table now says. `devvm-status` asks the guest's API when the Mac's
view of it fails, and names a stale forward when the two disagree.

The second was there from the start. PLAN.md's Phase 8 expected lima to
forward "the ports klipper-lb binds"; klipper-lb binds nothing. A LoadBalancer
port is a hostPort and a NodePort is kube-proxy's, both iptables DNAT, and
lima's socket scan cannot see either. The guest agent has a second detector
for exactly this — it runs `kubectl get service --watch` and reports NodePort
and LoadBalancer ports — but it looks `kubectl` up on its own PATH, a systemd
unit's has none, and the miss is logged at debug level and retried every ten
seconds forever. With no LoadBalancer service in the cluster since traefik was
dropped, nothing exercised it. The unit's `path` now carries the k3s package,
whose `kubectl` is the multicall binary; the agent runs as root and picks
`/etc/rancher/k3s/k3s.yaml` by itself.

Both come out when they stop being needed: the restart settings once the
train's lima is 2.3.0 or later *and* nixos-lima no longer forces the restart
(nixos-lima/nixos-lima#125, open); the PATH entry if nixos-lima ever supplies
a `kubectl` of its own.

**Revisit when.** A machine wants a role set neither output has — a third line
in the flake, and the question of whether the sets should be composed there
rather than enumerated. Or nix-darwin's linux-builder stops putting a private
key in the store, at which point the plumbing here is worth re-comparing
against it.

## D23 — One containerd, one content store: no dockerd, no registry *(2026-08-30)*

**Decision.** k3s already embeds containerd, so with the cluster enabled there
is exactly one daemon, and `nerdctl`, `buildkit` and `crictl` are all pointed at
`/run/k3s/containerd/containerd.sock` in namespace `k8s.io` through a generated
`/etc/nerdctl/nerdctl.toml` and `/etc/crictl.yaml`. An image built locally *is*
the image the cluster runs: no push, no pull, no `ctr import`. `docker` and
`docker-compose` are wrappers onto nerdctl. Without the cluster the same wiring
points at `virtualisation.containerd`'s own socket in namespace `default`, so
the socket and namespace are computed values and never literals.

**Why not dockerd.** `services.k3s.docker` no longer exists — the module
hard-removes the option — so routing the cluster at dockerd would mean
hand-rolling cri-dockerd. Running dockerd *alongside* k3s and bridging them
with a local registry works, and costs three copies of every image plus a
push/pull cycle in the inner loop. It is the fallback if a work compose file
genuinely cannot be made to work, not the starting point.

**The costs of sharing the namespace, accepted deliberately.** `nerdctl ps`
lists every pod sandbox in the cluster next to your own containers — roughly two
entries per pod. `nerdctl system prune` in `k8s.io` is aimed at the cluster's
images, not at your leftovers, which is the one place Docker Desktop muscle
memory is actively wrong. And the kubelet is a garbage collector on the same
store: above `imageGCHighThresholdPercent` it frees images it considers unused,
counting only CRI-managed containers as users, so an image built here that no
pod happens to be running is eligible. The thresholds are therefore raised to
95/90 via `--kubelet-arg` rather than left at 85/80. (Lowered to 80/70 once
the cluster's images came from a registry: D40, Image GC at 80 %.)

**The Mac-side wrappers do not guess the working directory.** `nerdctl`,
`docker` and `docker-compose` on the Mac are `limactl shell` wrappers. lima's
rule for the working directory is `cd $PWD || cd ~`, so a build started outside
the shared directory would quietly run against the guest user's home; the
wrappers pass `--workdir`, the real path under the mount and an empty immutable
directory anywhere else, so a relative path fails and a daemon query works from
wherever you are. They forward the Mac's environment, which compose reads, but
hold back the locale variables: the guest has its own, and one its glibc lacks
makes every bash in the chain warn. In the guest, nerdctl is rootful and every
call goes through `sudo -E`, which is why the forwarded environment survives.

**Registry credentials are resolved on the Mac and delivered per call, never
stored in the guest.** Docker Desktop never had this problem: its CLI runs on
the Mac, resolves credentials through the Mac's helpers at the moment of a pull
and sends them inside that one API request, and the daemon stores nothing.
Rancher Desktop's containerd mode recreates that with a credential server on
the Mac, a password file written into the VM on every start and a helper that
forwards each lookup over HTTP. Here nerdctl has no client on the Mac, but every
call already passes through the wrappers, so they carry the answer: for each
host in `devvm.registryAuth` they run the declared command — or reuse an answer
whose stated expiry is still ahead, kept 0600 in the per-user temp directory,
the same exposure as gcloud's own token store — and pass the result in one
variable. That variable rides the SSH session (`SendEnv` on the Mac, `AcceptEnv`
in the guest) rather than lima's `env` prefix, so it is on no command line on
either side. The session is on a connection of its own (`ControlPath=none`):
lima keeps a shared one, and a session on it gets only the variables that
connection was opened with (amended 2026-11-25, when carman's first
authenticated push arrived without its key). In the guest, `docker-credential-devvm` is nerdctl's credential
store: it answers from the variable for the declared hosts, returns the
protocol's not-found sentinel for everything else, and refuses `store`, so a
login cannot leave anything behind. The expiry comes from the issuer: for
Google, `gcloud config config-helper` reports the token's expiry and
`--min-expiry` refreshes one with little life left, which is also how kubectl's
GKE plugin decides. Rejected: a login that writes an hour-long token into the
guest's docker config (an hour on the guest's disk, for any container with a
bind mount to find), and a Rancher-style forwarder (a listening service, a
per-boot secret exchange, and a round trip for each of the many spellings
nerdctl asks about per pull). Accepted: a long-running nerdctl process
authenticates with the credential it started with, and the cluster's own pulls
are a separate path.

**Why buildkit needs its own unit.** `nerdctl build` needs buildkit, nixpkgs has
no module for it, and it has to be given both the socket *and* the namespace —
`--containerd-worker-addr` and `--containerd-worker-namespace` — or a built
image lands somewhere the cluster cannot see, which is the whole property being
bought.

**Revisit when.** A work repo needs something nerdctl cannot do, or the
cluster's images and the development images want different lifetimes — then the
registry fallback earns its three copies.

## D24 — Development services are launchd user agents on the Mac *(2026-09-06; superseded by D39)*

**Decision.** The services the work code expects at their default ports —
redis and postgres today — run on the Mac as nix-darwin services
(`modules/darwin/redis.nix`, `modules/darwin/postgresql.nix`): launchd user
agents with `KeepAlive`, bound to loopback, no passwords, data under
`~/.local/share/<service>`, and the server log beside the data because launchd
gives an agent nowhere else to write. nix-darwin's service modules are thin and
tuned for a Linux daemon, so each needs the same handful of fixes — package,
data directory, bind address — and those live in the module file with the
reason for each, never in the host file.

**Why.** The ergonomics of the manual installs they replaced (brew's redis,
Postgres.app), which is what the code was written against: always on,
`localhost:5432`, `psql` with no arguments, and the existing data directory
adopted rather than dumped. Two alternatives were argued and lost. A NixOS
`services.postgresql` in the guest has the richer module and Linux collation
parity, but it is a third runtime beside launchd and kubernetes with nothing the
other two lack once the data is in Linux anyway. The cluster is the right home
for "services the machine provides" — k3s's manifests directory would declare
them from this repo — and the wrong one today: it carries nothing daily, and a
database in the VM makes the VM's autostart mandatory (PLAN.md backlog), a
second change riding on the first. Rejected for now, not forever.

**Revisit when.** The cluster gets its first always-on workload — then redis
and postgres move together and autostart comes with them — or Linux parity
bites on the Mac: a collation that sorts differently from Cloud SQL, or an
extension nixpkgs cannot build for darwin.

## D25 — Host identity is the host file's: user, platform, state versions *(2026-09-17)*

**Decision.** `hosts/<name>.nix` states what only that machine knows, and
nothing twice: `nixpkgs.hostPlatform`, `system.primaryUser` once,
`system.stateVersion`, and `home.stateVersion` through
`home-manager.sharedModules` — beside the darwin modules only that host runs
(imported there) and the home modules only it takes (in the same
`sharedModules` list). `darwinConfigurations` is a map over the host names;
the common block derives the home path, `nix-homebrew.user`, the home-manager
user and `environment.variables.NIXHOST` from the name and the primary user.
Both state versions are set from the maximum of the day at a host's first
install and never moved, so a new machine starts current while the existing
ones keep theirs.

**Why.** D3 put identity in the host file; what it left were a username spelled
in the flake, a `home.stateVersion` in the shared home entry point, and a
justfile defaulting to `work`. Each was a second copy of a host fact — restated,
it drifts, and on the wrong machine a default checks the wrong configuration
without saying so. `sharedModules` is the host-level hook that needs no
username. `NIXHOST` from the configuration means the justfile never guesses;
a machine before its first switch exports it by hand (BOOTSTRAP.md), and that
is the whole cost. State versions gate defaults for data already on disk,
which is exactly what a fresh machine does not have — so it takes the current
ones, and an existing machine's never move because moving them is what
changes data.

**Revisit when.** A host wants a second user — the derivations from
`primaryUser` stop being the whole story — or nix-darwin learns to name the
flake attribute of the running system, which would retire `NIXHOST`.

*2026-09-20:* A role with two machines. `work-m4` is the employer's second
laptop and runs everything `work` runs, so what the host file held for the
employer — the services, the cask, the platform home modules and the licence
exception, the VM — moved to `modules/darwin/work.nix`, which both work hosts
import; the VM's mount is spelled from the primary user there. The host files
keep what the machine alone knows: the account (`alexm` on one, `alex` on the
other), `work`'s Homebrew history, the state versions. `work`'s derivation
did not change. The home half of the same split was already
`modules/home/work.nix`.

## D26 — Markdown stays wrapped on disk, unwrapped in transit *(2026-09-21)*

Prose in markdown files keeps the hard wrap at 80 columns that deno fmt gives
it: the shape diffs read well in and the one every other tool produces. Reading
and processing get an unwrapped copy instead, because a 55-column pane turns an
80-column source into a long-short stutter — glow keeps every source line break
and has no reflow. So `glo` (`modules/home/glow.nix`) pipes its input through
`deno fmt --prose-wrap never` before glow, and the tmux reading split
(`prefix g`, `modules/home/tmux.nix`) pastes the clipboard into it; in vim
(`modules/home/vim`) `,f` on the buffer runs formatprg — deno, wrapping at 80,
for the file — while `gq` (and `,f` on a selection, its alias) runs a formatexpr
that joins the range, for text about to be pasted somewhere narrow or handed to
a model. One formatter, two directions, chosen by what the text is for; deno was
already the markdown formatter, so no package was added. The reading width
itself is 55 text columns, the 55–65 a monospace line reads best at: glow takes
the terminal's width, so the split is 59 columns, 55 plus glow's two-column
margins.

*2026-09-22:* `glo` grew a second pass, `modules/home/glo-tables.ts`. Glamour
lays a table out at the block's full width, every column an equal share, headers
cut to an ellipsis and cells wrapped by character, so a table the terminal
cannot hold becomes one `**Header:** value` block per row instead; tables that
fit stay tables. Glow exposes no knob for this: the one option glamour has turns
cell wrapping off, which clips instead.

*2026-12-06:* in vim, a third shape: wrapped at 55, which fits the 59-column
scratchpad split (`prefix e`) beside vim's four line-number columns, so a draft
reads there without the stutter and pastes as it reads. On Alex's choice, in
markdown `,f` now wraps the buffer at 55 and `,F` at 80 (the on-disk shape
above, still formatprg); `gw{motion}` wraps a range at 55 and `,f` on a
selection is its alias, no longer `gq`'s. `gq` still unwraps. Vim's own `gw`
ignores formatexpr and does not know markdown, so taking it in markdown buffers
loses nothing used.

## D27 — One persistent Markdown scratchpad, explicit clipboard copy *(2026-09-22)*

**Decision.** `~/.scratchpad/scratchpad.md` is the reusable draft, outside any repository
and written by Vim rather than managed by Nix. Tmux `prefix e` opens it in a
59-column side pane with the configured Vim, or focuses its existing pane
within the same tmux server, selecting its window through the invoking
session. An unrelated session links that window instead of switching the
client to another session. Normal saves retain the draft; quitting closes
the pane. In that buffer only, `,y` copies the whole current document,
including unsaved edits, to the macOS clipboard. Harper stays opt-in via
`,sp`, as in other Markdown buffers.

**Why.** A hotkey removes file selection from quick writing, persistence lets
an unfinished thought survive closing the editor, and reusing the pane avoids
competing editors for the same file. Copying is deliberate: saving or closing
a note should not replace something copied elsewhere. `prefix g` previews a
copied draft through the existing Markdown reader.

The scratchpad has its own working directory and a Nix-managed `.moxide.toml`
workspace marker. Opening the former `~/.scratchpad.md` with `$HOME` as cwd
made markdown-oxide index the home directory; macOS privacy logs attributed
its protected-folder accesses to Alacritty, producing repeated “data from
other apps” prompts. Containing the workspace avoids those accesses without
granting broader permissions. Existing drafts move from `~/.scratchpad.md`
to `~/.scratchpad/scratchpad.md`; the draft itself remains unmanaged.

*2026-12-01:* `prefix E` opens the same draft in a pane below the current
one, at tmux's default half height, for a window too narrow for a side pane.
The one-editor rule still holds: when the scratchpad is already open, `E`
selects it where it is, as `e` does, rather than moving it.

**Revisit when.** One draft stops being enough, or scratchpads need to be
shared across independent tmux servers.

## D28 — Command-@ invokes native window focus system-wide *(2026-09-22)*

**Decision.** Native macOS shortcut 9, "Move focus to active or next window",
uses logical `⌘@` (Command + physical Caps Lock with our Karabiner remaps). Activation
merges that entry into `com.apple.symbolichotkeys` and reloads the settings;
other shortcuts are preserved. The binding applies in every app. Native
fullscreen and Spaces stay in use.

**Why.** The native action was verified to move focus between fullscreen
Alacritty windows on separate displays, where Command-backtick did not.
Reusing it avoids a window-management helper and keeps window focus at the
UI layer, separate from tmux's Control-based bindings. Command-@ avoids
Command-J's proximity to Quit on Dvorak and has no common native app binding
we need to retain.

**Revisit when.** Cycling across apps becomes undesirable, or an app's
Command-@ action is more valuable than the global shortcut.

## D29 — Explicit, disposable tmux views *(2026-09-22)*

**Decision.** Alacritty keeps opening a plain login shell. Run
`tmux-view [existing-session]` from another terminal to create and attach a
temporary grouped session. Omitting the name uses tmux's default current
session, so the usual single session `0` needs no argument. An existing
session is required; this command does not create the original session.
It shares all windows and processes, with its own
selected window. Detaching or closing that terminal destroys only the view;
the original session remains. Cleanup is set on the temporary session only,
after attachment. The scratchpad selects its window in the current session.

**Why.** A second display needs independent window selection, but a detached
view has no useful state to preserve. Grouped sessions keep processes alive
without duplicate shells or automatic attachment. Pane layout and active pane
remain shared within each window; use different windows for independent work.

**Revisit when.** Separate pane selection within one shared window is needed,
or restoring a particular view's selected window becomes useful.

## D30 — Tmux split widths and movement keys *(2026-09-22)*

**Decision.** Tmux `prefix s` opens a 59-column side pane; `prefix S` opens
an 84-column one. The existing directory convention remains: lowercase
inherits the current pane's directory, uppercase uses the session's start
directory. The reading and scratchpad bindings keep their 59-column width.

After the prefix, `h/j/k/l` select panes, `H/J/K/L` resize them, and
`Ctrl-a/Ctrl-e` swap the current window left/right and follow it. This leaves
`Ctrl-h` available for its familiar delete behavior. Movement and resizing
are repeatable. Adjacent swaps wrap natively at the ends; wrapping exchanges
the first and last windows. Explicit source selection prevents a marked
window from taking the current window's place as the swap source. `T`
is unbound; there are no separate beginning/end movement keys.

*2026-12-02:* `prefix a` and `prefix A` ask for a tab's number and join that
tab beside the current pane, right and below, as `s` and `v` split it: the
reverse of tmux's own `prefix !`, which breaks a pane out into a tab.
- The prompt takes one digit and acts on it without Enter. Tabs past 9 are
  out of its reach; there are rarely that many.
- A split tab gives its active pane, as `join-pane` does. Fitting its whole
  layout in was considered and dropped: `!` and `z` cover the rest.

## D31 — Merge the remote base branch with gup/gupp *(2026-09-23)*

**Decision.** Bash functions `gup [-r remote] [branch]` and
`gupp [-r remote] [branch]` merge a remote base branch into the checked-out
branch; `gupp` also runs plain `git push` after success. The remote defaults
to `origin`, and the branch defaults to the remote's advertised HEAD, queried
each time rather than inferred from a possibly stale local `origin/HEAD`.
An explicit branch bypasses discovery. Only that branch is fetched, and
`FETCH_HEAD` identifies the fetched commit even with custom fetch mappings.

Git's normal merge behavior and local-change checks apply; no automatic
stash or rebase. Fetch or merge failure stops the sequence. The source remote
does not change the push destination: Git's existing push configuration
decides that. Detached HEAD is rejected. These are shell functions alongside
the existing shortcuts, not Git aliases or replacements for `git pull`.

## D32 — Builds trust the endpoint scanner through the daemon's CA variable *(2026-11-18)*

**Decision.** On the work hosts the nix daemon's `NIX_SSL_CERT_FILE` is
`/etc/nix/build-ca-certificates.crt`, a link every switch aims: at the bundle
the endpoint scanner builds for nix when that file is readable, at the bundle
nix-darwin would have used when it is not (`modules/darwin/work.nix`). Only
the daemon's launchd environment is set; shells and `nix.conf` are left as
they were.

**Why.** The scanner re-signs TLS to the package hosts — Go's proxy, GitHub,
npm, crates.io, PyPI; not cache.nixos.org — under its own root, which is in
the macOS keychain and in the per-tool bundles it maintains. Its nix rule
writes `ssl-cert-file` into nix.conf, and that covers nix's own downloads
only. A fixed-output build gets its trust another way: `NIX_SSL_CERT_FILE` is
in nixpkgs' `proxyImpureEnvVars`, so it is taken from the *daemon's
environment*, where nix-darwin puts `/etc/ssl/certs/ca-certificates.crt`, and
cacert's setup hook copies it to `SSL_CERT_FILE`. That bundle has no scanner
root, so every fetcher that verifies failed on "certificate signed by unknown
authority": Go modules, npm and cargo vendoring, git. It went unseen because
`fetchurl` with a real hash skips verification altogether, and that is most
fetches.

**Why a link, and not the scanner's path in the variable.** The variable is
not only what builds are handed: it is also the daemon's own `ssl-cert-file`
wherever nix.conf does not set one, and nix does not check that the file
exists. Measured with nix 2.34.9: a path that is not there fails every
download with curl 77, substitution from cache.nixos.org included. Naming the
scanner's file outright would do that to any work laptop the scanner has not
reached. The link costs one line of activation and a path without spaces in
it. What it does not do is follow the scanner between switches: installed
after a switch, builds keep failing as before until the next one; removed
after a switch, the link dangles and the daemon's downloads fail until the
next one — the same exposure the scanner's own nix.conf line already carries.
"The next one" includes a daemon restart, which the switch performs when it
re-aims the link (dated note below).

**Why not the alternatives.** `security.pki.certificateFiles` wants the
certificate at evaluation time, which puts the employer's root, organisation
id in its name, in a public repo and breaks at rotation. `nix.envVars` is
nix-darwin's internal option and also rewrites the variable in every shell,
where the scanner already exports its own (D10). nix's `impure-env` setting
would hand builds the variable without touching the daemon's own downloads,
but it is experimental and its value is split on whitespace.

**Known, and left alone.**
- A **placeholder hash** in `fetchurl` or `fetchFromGitHub` still fails with
  a TLS error: for that case alone nixpkgs sets `SSL_CERT_FILE` to cacert's
  own bundle in the store, which nothing here reaches.
- The scanner writes its nix.conf block **into the nix store**:
  `/etc/nix/nix.conf` is a link to nix-darwin's generated file, and the write
  goes through it. `nix store verify` reports that path as modified, a repair
  would remove the block, and every switch that regenerates nix.conf drops it
  until the scanner's drift repair puts it back. Harmless so far. The daemon
  no longer depends on the block, but the `nix` you run does — a flake fetch
  from GitHub happens in the client, whose environment still names the stock
  bundle — so it stays the scanner's to maintain.
- `just switch` builds as root, where sudo has reset the variable. Untested
  whether such a build goes through the daemon; `just build` first is the
  order that certainly does.
- Outside a build, nixpkgs' curl falls back to the macOS keychain, so a test
  from a shell passes whatever bundle it is given. `--cacert` switches the
  fallback off; a probe derivation is the honest test.

**Revisit when.** The scanner's nix rule covers the daemon's environment
itself, or nix hands fixed-output builds its own `ssl-cert-file` — either
makes the link redundant. Or `sandbox` is turned on here: the link's target
is outside the store, and a sandboxed build cannot read it (NixOS/nix#12698).

*2026-12-04:* nix.conf names the link too (`nix.settings.ssl-cert-file`, work
hosts only). The 26.11 build's nix.conf is a fresh store path without the
scanner's block, and with it the client's GitHub fetches (`just update`, a
new flake input) failed with curl 60, "unable to get local issuer
certificate", while the daemon was fine. The client's trust no longer waits
on the scanner rewriting a store file after each switch. A block it still
adds comes later in the file and names the bundle the link points at.

*2026-12-11:* The employer replaced Aikido with its own scanner, Spare
Device Protection; the link now aims at its `ca-bundle.pem` (stock roots
plus its own). It writes no nix.conf block, and its current root is
name-constrained to package registries (npm, PyPI, Go's proxy, crates.io,
ghcr.io and the like), so GitHub and cache.nixos.org are not re-signed; its
next root drops that constraint. Uninstalling Aikido showed that a running
daemon keeps the link target it resolved at start: with the link re-aimed
at the stock bundle, the daemon still named Aikido's deleted file in curl
77 until it was restarted. Activation now restarts the daemon when it
re-aims the link, as nix-darwin does for a changed nix.conf (HUP, then wait
until it answers). That happens only when the target changes — the scanner
installed or removed — not on every switch.

## D33 — Claude Code gets carman's memory through the `claude` function *(2026-11-19)*

**Decision.** On the work hosts every Claude Code session runs with carman's
memory, `cmem`: the client and its hook settings come from the `carman` flake
input, and the `claude` function (D20) hands the session both —
`--settings <store path>` for the hooks, `CMEM_TOKEN` read from 1Password
beside claude's own token (`modules/home/work.nix`). `cmem` is on PATH, and a
function of the same name gives a shell the token for one command. Client
only: the service is a workload on the dev VM's cluster, deployed and owned by
carman's `scripts/deploy.sh`, reached at `127.0.0.1:8377` through lima's
forward of its LoadBalancer (DEVVM.md, Ports).

**Why `--settings`.** The hooks have to be in Claude Code's settings, and
`~/.claude/settings.json` is the harness's (D13). `--settings` adds a file to
what the harness already loads — measured on 2.1.311: the same model,
permission mode, plugins, MCP servers and tool count with and without it, and
subcommands (`mcp list`, `plugin list`, `--version`) pass through — so the
hooks are declared here and the file the harness rewrites is never touched.
The settings file is a store path that names the hook by store path: a session
keeps the client it started with across a switch, and removing the wiring is
reverting this commit rather than editing a file by hand.

**Why the function.** The token is the session's own credential, the same
case as `CLAUDE_CODE_OAUTH_TOKEN` in D20 — inherited by the hooks and by every
`cmem` the agent runs, never exported into the shell, never on disk. Claude's
token still gates the launch; the memory's does not. If that read fails the
session starts anyway and the hook says in its first context line that memory
could not be reached, which is also all that happens with the VM down: the
hook exits 0 in milliseconds on a refused connection, and gives the service
three seconds at most.

**Why the work module.** carman is not the employer's, but everything this
leans on is a work host's: the `claude` function, 1Password (D19) and the
cluster. It moves to a module of its own when a machine without those wants
it.

**Why the overlay.** `pkgs.carman` is carman's packages built with this
repo's nixpkgs, so the input's own nixpkgs is never evaluated and the Go
toolchain is the release train's. It is set in `modules/darwin/work.nix`,
where the unfree predicate is and for the same reason (D18).

**Known, and left alone.**
- The cluster's token Secret is made once, at carman's first deploy, and the
  1Password item is a copy of it. Deleting the Secret — or the state disk —
  makes new tokens, and the item has to be written again from carman's side.
- A second work laptop has the item (it is the account's) but its own VM has
  no service until carman is deployed there; sessions say so and carry on.
- Claude Code's built-in memory is off in these sessions *(2026-11-19,
  later the same day, once its contents were imported)*: `disableAutoMemory`
  in `modules/home/work.nix` puts `autoMemoryEnabled: false` in the settings
  file. Measured on 2.1.311 in a repository with built-in memories — the key
  takes effect through `--settings`: the memory section and the `MEMORY.md`
  index are gone from the session, the cmem index is there. Nothing is
  deleted; the files stay under `~/.claude/projects` and `false` brings them
  back. A `claude` started any other way than the function has built-in
  memory and no cmem.
- `cmem` typed at a prompt reads the token even for commands that need none
  (`cmem scope`); `command cmem` is the binary.
- A session opened while the VM is down has no memory for its whole life.
  The VM was not started at login when this was written; since D36 it is.

*2026-11-19, later:* the memory's token is read from the login keychain,
not from 1Password at launch (D35), so starting a session asks for nothing.
"Why the function" above still holds except for where the value comes from.
The copy that can drift is now the keychain's as well as 1Password's:
after the cluster's Secret is remade, carman rewrites the item and
`keychain-sync` brings the Mac along.

*2026-11-19, later still:* the settings file also carries a hint
(`unreachableHint`), which the client appends to what a session is told
when it starts without memory: run `devvm-doctor` (D36). In the file and
not the function's environment, which holds the secret and nothing else;
the option was asked of carman for that reason. It goes with the VM when
the service moves off it.

**Revisit when.** The harness grows a declared-settings file of its own
(D13's condition, and then the hooks go there); the service moves off the
laptop's VM, which changes the URL and probably the token's home; or a second
harness wants the same memory, which is the point to split the module out.

## D34 — Git reaches GitHub with gh's login, not the ssh key *(2026-11-19)*

**Decision.** On every host git dials GitHub over HTTPS, whatever form a
remote is written in: `url."https://github.com/".insteadOf` for both ssh
forms, in `modules/home/gh.nix`. Over HTTPS git asks the credential helper,
which `programs.gh` in the same file makes `gh auth git-credential` for
github.com, so a fetch or a push uses the token `gh` keeps in the keychain
and nothing prompts — in a shell, in an agent's session, in whatever either
starts. Remotes are not edited; gh writes HTTPS ones into new clones
(`git_protocol`). The ssh key in the password manager (D19) is no longer
what GitHub's git uses, and is still what every other host gets.

**Why.** Every ssh use of the key is approved in 1Password, and an approval
lasts until 1Password locks. With several sessions open, each lock cost each
of them a Touch ID at its next fetch or push, and an agent working unattended
simply stopped there. The prompt was guarding less than it appeared to: `gh`
is logged in with `repo` scope and an agent calls it freely, so a session
could already write to any repository the account can — through the API, with
no prompt. Moving git's transport onto that same credential adds almost
nothing to what a session holds, and removes the one step that needed a
person.

**Why everywhere, and not the session alone.** It began, the same day, as
git settings in a Claude Code session's environment (`GIT_CONFIG_COUNT`, set
by the `claude` function): the narrowest place that worked, and it kept the
key in a person's own shell. That left every session not started through the
function — a script, another harness — on ssh and waiting, and one machine
with two ways to reach GitHub. The approval a person gave at each lock was
guarding nothing the token beside it did not already allow, so the shell
gave it up too and the function carries no git settings.

**Why a rewrite, and not HTTPS remotes alone.** ssh-form URLs keep arriving
from outside a clone's config — a pasted command, a README, a dependency, a
submodule — and each would fall back to the key and its prompt. Two lines
make the form of a URL not matter. With them, converting the existing
remotes is cosmetic, and was not done.

**Why not the alternatives.**
- *Longer approvals* — 1Password's "remember" setting raised to hours, plus a
  long `ControlPersist` — make prompts rarer, not absent: a lock, a sleep or a
  tunnel flap still stops an unattended agent. The setting is made by hand in
  the app and covers every key the agent holds.
- *An ssh key that does not prompt* — this one copied out of the password
  manager, or a second — is another standing credential as broad as the
  account, beside a token pull requests need regardless. It reverses D19,
  takes steps by hand on each Mac, and would serve only what speaks ssh to
  GitHub without git: a search of the local clones found no such build or
  dependency *(2026-11-19)*.
- *A fine-grained token* scoped to chosen repositories is the tighter version
  of this decision, not a different one, kept the way D35 keeps tokens. It
  needs the organisation to approve it and narrows `gh` with it. Not yet.

**Known, and left alone.**
- This removes the last per-session human step before a push. What stands
  between an agent and a branch is now GitHub's branch protection alone.
- A Mac where gh has no login can fetch public repositories from GitHub and
  nothing else, until `gh auth login` (BOOTSTRAP.md). The bootstrap clone is
  public and HTTPS, so a new machine is not stuck.
- A remote still reads `git@github.com:…` while git's errors name
  `https://github.com/…`.
- gh's token needs the `workflow` scope before a push that touches
  `.github/workflows` is accepted over HTTPS; the ssh key was never asked.
  `gh auth refresh -s workflow` adds it, by hand — done on `work`
  *(2026-11-19)*, so a session there can change CI on a branch it pushes.
- Measured: with ssh made to fail, `ls-remote` and `push --dry-run` succeed
  against this repo and a private employer one, by their ssh-form URLs. The
  remote-URL include that turns this repo's hooks on (D9) matches the URL as
  the clone's config writes it — `insteadOf` changes what git dials, not
  what the config says — so it lists both forms.
- Only github.com. A remote anywhere else still uses the key and still
  prompts.
- ssh to github.com itself gets no agent (`IdentityAgent none`,
  `modules/home/ssh.nix`): with git on HTTPS nothing needs it, and agents
  checking their access with `ssh -T git@github.com` still asked 1Password
  for the key about once a day. It now fails at once with
  `Permission denied (publickey)`, after a harmless "Load key … invalid
  format" from 1Password's bookmark. `gh auth status` is the check
  (amended 2026-11-26, when a watcher caught a headless run's probe).
- The `claude` function sets `GIT_TERMINAL_PROMPT=0` and `GH_PROMPT_DISABLED=1`.
  Measured, a session's tools have no terminal, so neither git nor gh could
  wait on one before: the variables change the error an agent reads
  ("terminal prompts disabled" for "Device not configured") and hold if a
  tool is ever given a terminal.

**Revisit when.** The employer requires the hardware-backed key for pushes;
the fine-grained token becomes worth its approval; or 1Password grows an
approval that outlives a lock for one named key, which would put the agent
back on ssh.

## D35 — Tokens for unattended use: 1Password is the record, the login keychain the working copy *(2026-11-19)*

**Decision.** A token that a session or an unattended run needs with nobody
to approve it has two homes. 1Password holds the record. The login keychain
holds a copy, as a generic-password item named in `keychainCopies`
(`modules/home/work.nix`), and readers take it from there with
`security find-generic-password -s <name> -w`. `keychain-sync` refreshes
every copy from its `op://` reference — run by hand, one approval, after a
rotation or on a new Mac. Two items today: `cmem-laptop-token`, which the
`claude` and `cmem` functions read, and `claude-test-token`, the
inference-only Claude token that test runs hand to their containers.

**Why.** Approval per use had become a tax on work that could not pay it:
six prompts in ninety minutes of benchmark runs, one run lost to a timeout,
nothing possible overnight, and a prompt at every session start. And for
these tokens it was guarding little. Measured on `work`: the claude.ai login
itself is a keychain item any process can read silently, and the memory's
tokens are in a cluster Secret the kubeconfig on disk can read. A token no
stronger than what already sits beside it gains nothing from a gate of its
own.

**What may go in the keychain.** Only a token that is narrow, revocable and
acceptable in the hands of any process running as the user — because that
is who can read it. An item written by `security` lists `security` as its
trusted reader, and anything can run `security`; there is no per-caller
control to lean on. What reaches data or changes infrastructure stays
behind an approval: the ssh key (D19), Spacelift (D20), the vault at large.

**Why the keychain and not a file or the cluster.** It is where the tokens
of this class already are — the harness's login, gh's. It is encrypted
under the login password, unlocked from login to logout (`no-timeout` here,
so through screen lock and sleep), and outside every checkout an agent's
file tools walk. A cluster Secret would put the token in the guest at rest,
which D23 keeps credentials out of; a run still hands it to a container for
its lifetime, as before.

**Why per machine.** The keychain is local to one Mac, and that is the
point for the memory's token: when the memory moves from this Mac's cluster
to a shared service, each machine's pointer to it is its own local secret.
The URL is still declared (`cmemUrl`); it joins the token when it stops
being loopback.

**Shape.** The value is written through `security -i` on standard input, so
it is never on a command line. A missing item is not an error at session
start: the session runs and the memory's hook says it has no token.

**Known, and left alone.**
- Nothing reads the keychain before the first login after a reboot, and a
  system daemon or a plain ssh login never does. A job in the user's own
  session does.
- A login password reset without the old password leaves a new, empty
  keychain. `keychain-sync` is the recovery.
- No history and no audit on the copy; rotation is 1Password first, then
  `keychain-sync`.
- Not measured: how long a `claude setup-token` token lives, or how one is
  revoked short of the account.

**Revisit when.** A token of a different class is proposed for the list —
that is a new decision, not a new line; a run needs a token inside the
cluster at rest (the in-cluster design with carman); or 1Password offers an
approval that survives a lock for named items, which would let the copy go.

*2026-11-26:* a third item, `dispatcher-host-token`, the messaging token of
D46. It is the same class: the kubeconfig on disk reads it from the
cluster's `dispatcher-tokens` Secret.

*2026-11-27:* the Claude token is now two items, one per account, in place of
`claude-test-token`: `claude-token-account-a` (the Sparelabs record) and
`claude-token-account-b` (`op://Employee/Personal Claude API Key`). Alex's
choice, so either account is one keychain read away. They also feed carman's
egress proxy, and switching between them is carman's job. carman pipes the
chosen item into the cluster's `model-credential` Secret and restarts the
proxy, so one of them is in the cluster at rest, by choice. This repository
keeps both copies refreshed and never touches the proxy. Neither 1Password
item was changed.

*2026-12-05:* a third account, `claude-token-account-c`
(`op://Private/Claude Account C Key`), on Alex's word, when Fable was
refused on both others. Same class and same path to the proxy as a and b.
The 1Password item was not changed.

## D36 — The dev VM is kept up by launchd and checked by a doctor that repairs nothing *(2026-11-19)*

**Decision.** Three things, all in `modules/darwin/devvm.nix`, on every host
that runs the VM.

- A launchd user agent, `org.nixos.devvm`, runs `limactl start --foreground`
  through `devvm-run`: the VM starts at login, comes back when the host agent
  dies, and is shut down cleanly when launchd stops the job at logout.
  `just devvm-up` starts the VM through the same job.
- `devvm-doctor` checks every layer above the instance and prints, for each
  fault, what is wrong and the cure DEVVM.md already gives. It changes
  nothing. A second agent runs it every two minutes and posts a notification
  when the verdict has changed and held for two runs.
- lima is 2.3.0 or later: the release train's own from 26.11, and until then
  nixpkgs-unstable's (`devvm.package`), ahead of the 26.05 train's 2.1.3.

**Why.** The cluster carries a workload every Claude Code session expects —
carman's memory (D33) — which is the trigger the autostart backlog item
waited for. Until now the VM was up only if someone had started it, died
uncleanly at every Mac restart, and could lose its port forwards with
nothing saying so.

**Why the job is shaped this way.** Each line is measured *(2026-11-19)*.
- `--foreground` makes `limactl` become the host agent, so the job's process
  is the VM and launchd's SIGTERM reaches it: the guest was down, with a
  synced filesystem, in 5 to 7 seconds.
- `KeepAlive = { SuccessfulExit = false; }`: `limactl stop` ends the host
  agent with status 0 and the job stays down; a `kill -9` had the VM ready
  again in 27 seconds.
- `devvm-run` exits 0 when there is no instance, because `limactl start`
  would create one from lima's default template, and when the VM is already
  running, because redirecting the logs would truncate a live agent's.
- The job names `devvm-run` by its profile path. nix-darwin reloads an agent
  whose plist changed, and a reload is a VM restart; by store path every
  nixpkgs bump would be one. A new lima reaches the VM at its next start, as
  it always has (D22 makes the same choice for the guest's lima units). The
  path is the system profile's, which `darwin-rebuild` sets before it
  activates. `/run/current-system` is linked after the agents are loaded: on
  the switch that first added the job launchd found no program there, failed
  with `EX_CONFIG` and never tried again — on `work`, the first version.

**Why the doctor repairs nothing.** Its one disruptive cure is
`limactl restart`, which also ends a build on the builder and every nerdctl
container. Alex's call: notify only, revisit once the notifications say how
often it would have fired. The harmless cures stay manual with it, so the
tool has one mode and any agent can run it.

**What the doctor's checks came from.** Testing it found the stale-forward
fault (DEVVM.md) to be per port: on lima 2.1.3 the third guest agent restart
of four killed every forward except the API's, and a doctor that asked the
API alone called that healthy. So it connects to every port the host agent
listens on and asks the guest about any that hang up at once. On 2.3.0 ten
restarts in a row left nothing stale — evidence for the upstream fix
(lima-vm/lima#5557), which is why lima moved.

**Why unstable for one package.** D6 keeps the three release-train inputs
matched; this is a fourth input used for exactly one package, pinned in the
lock like the rest, and the lock already held it as nixos-lima's own. 26.11
is not branched for darwin yet. It goes when the train's lima is 2.3.0 or
later.

**Why the guest has no NTP client** *(2026-11-20)*. lima 2.3.0 sets the
guest's clock to the Mac's whenever the two differ by more than 100 ms,
checked every 10 seconds, and has no setting to stop it. timesyncd steered the
guest toward NTP, which this Mac's clock trails by about 126 ms: macOS
corrects in coarse steps, here ±48 ms over a 90 ms round trip. The first night
on 2.3.0, lima set the guest back about 130 ms 1,502 times in six hours, while
timesyncd held the kernel's frequency correction at its +500 ppm limit. With
one source the guest is exactly as right as the Mac. That is close enough for
every certificate and signed request it handles, and lima corrects the guest
within 10 seconds of a wake. The doctor's cure for a clock that stays off is
now a guest agent restart, which 2.3.0 survives with every forward intact.

**Known, and left alone.**
- A deliberate `just devvm-down` is reported like any other stop, once.
- The notification is `osascript`'s; whether it shows is the Mac's
  notification settings for Script Editor.
- nerdctl containers come back after a restart only if they were created
  with a restart policy.
- Nothing here backs up the state disk.

**Revisit when.** The notifications show a fault whose cure is always the
same restart — then the doctor may apply it, rate-limited; 26.11 lands with
lima at 2.3.0 or later; or the VM's sleep and wake starts producing faults,
which it has not in 37 days of daily lid-closed sleep.

*2026-12-04:* The unstable override went with 26.11. The train's lima is
2.3.0, the same store path the override built, so `devvm.package` is back to
its default, `pkgs.lima`, and the `nixpkgs-unstable` input is gone.
nixos-lima's own unstable input feeds only a devShell of its own, so it
follows `nixpkgs` and the lock holds one nixpkgs.

## D37 — On the work hosts, a plugged-in Mac stays awake while the dev VM runs *(2026-11-20)*

**Decision.** `devvm.keepAwake`, off by default and on for the work hosts
(`modules/darwin/work.nix`). With it, the job that keeps the VM (D36) starts
`caffeinate -s -w` on the host agent's own pid before becoming it: a
PreventSystemSleep assertion that lasts exactly as long as the VM, and that
macOS honors on AC power only. The display sleeps and locks as before, and
on battery the Mac sleeps as before. `personal` keeps its VM up and takes no
part in this.

**Why.** The cluster runs agents on a schedule — carman's, one of them at
night. A sleeping Mac freezes the VM, and a plugged-in Mac slept anyway:
over one morning *(2026-11-19)* it cycled between sleep and short
maintenance wakes about every 16 minutes, and the guest's journal has lines
only inside those wakes. A scheduled run is then not merely late: it can
start in one wake and be frozen mid-run by the next sleep.

**Why this shape.**
- Tied to the VM and to nothing else, so `just devvm-down` releases it and
  a host without the VM never holds it.
- `caffeinate -s` rather than a `pmset` setting: it is scoped to AC by the
  system, needs no root and leaves no setting behind when the option goes.
- `-w` on the pid, and not `caffeinate limactl …`: the job's process has to
  stay the host agent, which is what launchd's SIGTERM must reach (D36).

**Why not the alternatives.**
- *A scheduled wake* (`pmset repeat`) holds one repeating time, and the
  schedule has more than one; a wake with nothing asserting lasts under a
  minute; and with the assertion there is no sleep on AC to wake from.
- *`pmset disablesleep`* applies on battery too.

**Known, and left alone.**
- Plugged in with the lid closed, the Mac keeps running and stays warm. It
  should not travel in a bag while on external power.
- It holds through a closed lid, measured the first night
  *(2026-11-20)*: lid closed on AC from 03:15 to 08:56, and macOS answered
  the close with "Clamshell Sleep" into dark wake and never entered sleep.
  The guest's journal has no gap over three minutes in those hours, and
  the nightly run started on time two minutes after the close and
  finished. The night before, without it, the guest ran in under half the
  minutes of a comparable stretch, in bursts about 16 minutes apart.
- On battery at a run's time the run waits for the next wake; how long it
  may wait is the schedule's own business (a CronJob's
  `startingDeadlineSeconds`).
- `devvm-doctor` reports a launchd-kept VM that nothing is holding awake.
- *(2026-11-22)* A restart left a gap. The assertion was tied to the run, so
  it ended with the old run, and the new run took it only after its status
  check: on the restart test, a closed Mac on AC entered "Clamshell Sleep" in
  the second the old run ended, and the VM started 15 minutes later, at a
  maintenance wake. After a crash launchd waits 30 s, so the gap is certain
  there. Now the assertion is taken first, holds for two minutes after the
  run ends, and lives in a session of its own, since launchd kills a job's
  process group when the job ends; tested in isolation with that kill.

**Revisit when.** The scheduled work moves off the laptop with the memory
service; or the fan or the heat with the lid closed becomes a complaint.

## D38 — Alex's shell, exported for the agent pod as a flake output *(2026-11-20)*

**Decision.** `packages.aarch64-linux.agent-home`, built from
`homeConfigurations.agent` (`modules/home/agent.nix`): the shared home
modules — bash with its prompt and readline, tmux with its bindings and the
scratchpad, vim with its plugins and language servers, git, the GNU
userland and the staples — for a Linux user `agent` whose home is
`/home/agent`. The image for carman's standing agent pod copies its closure.
This repository owns it, and the image is rebuilt to pick up a change. The
tree holds `profile` (home-manager's package set), `home` (its dotfiles) and
`bin/agent-home-link`, which puts both into the home volume when the pod
starts.

**Why.** Alex wants the pod's shell to feel like his own, the scratchpad
above all. The same modules configure the Mac, so one change lands in both.

**Why this shape.**
- home-manager builds it but does not activate it: activation needs a nix
  daemon and a writable profile, and the pod has neither. What activation
  would do here is a profile link and one link per file, and
  agent-home-link does both.
- The home is a volume that hides whatever the image puts there, so the
  links are made at every start. Links an earlier image made and this one
  does not are removed; a real file in the way is kept beside its link as
  `<name>.before-agent-home`.
- What is macOS-only is a condition in the shared modules, not a copy:
  tmux's `prefix g` (pbpaste) exists on the Mac only, `prefix y` sends the
  scrollback through OSC 52 elsewhere, vim's pasteboard support follows the
  platform, and UTM and the terminal font are Mac-only packages. The Mac's
  build is unchanged but for one tmux comment.
- Two Linux-only lines, both measured in `node:22-slim` as the pod's uid:
  Debian's `/etc/profile` resets `PATH` in every login shell, tmux's panes
  among them, so `.bashrc` puts the profile back in front; and
  home-manager's default carries every glibc locale, 220 MiB, where one
  will do.

**What is left out.** The employer's module (the `claude` wrapper, the
keychain copies, 1Password, spacectl), gcloud and k8s but for helm (the
image brings kubectl), a project's toolchain such as Go (the project's
own flake pins it, at the version its checks use), gh and ssh (logins),
node (the image has its own), glow (its config path and `prefix g` are
macOS's), alacritty, karabiner, and the git identity: commits from the pod
carry whatever identity the pod is given. Nothing in the tree is secret; it
is this public repository's modules.

**Known, and left alone.**
- The closure is 1.7 GiB, most of it vim's language servers. The image
  never leaves the machine.
- vim is a non-default build, so the builder compiles it rather than
  substituting it.
- Session variables reach login shells only, which tmux's panes are; the
  tmux server itself runs with the pod's environment.

**The `desk` session** *(2026-11-20)*. On the work Macs, tmux makes a session
`desk` when its server starts. It runs the attach (`desk`, carman's script)
in a loop that attaches again whenever the attach ends, so the session
outlives a pod or VM restart; a non-zero exit means the pod is unreachable,
and the loop says so and waits 5 seconds. carman keeps the attach's exit
status to that contract. `tmux ls` lists `desk`, and `tmux attach -t desk`
enters it, as Alex asked.
- The session's own status bar and prefix are off, so the bar in view is
  the pod's. C-Space there opens a key table, `deskprefix`, in which the
  session keys act on the Mac's tmux exactly as in any other session —
  `(`, `)`, `w`, `B`, `d`, `D`, `C-z` — and so does `g`, the reading split
  of the Mac's clipboard, where the pod's copies land. Every other key goes
  to the pod as C-Space and that key. One set of keys everywhere: Alex's request, after
  a first version without the table sent `prefix )` into `desk` and then
  could not leave it, and detached every client on `desk` with one `d`.
- `set-clipboard on`, in both tmuxes, lets a copy made in the pod reach the
  terminal, whether tmux's own or a program's such as Claude Code's
  `/copy`. Alex chose that knowing it lets anything in the pod, the agent
  included, overwrite (not read) his clipboard. The pod's tmux treats a
  tmux terminal as having true colour and a clipboard.

Measured on an isolated server with a stand-in pod and two clients, one on
`0` and one on `desk`:
- typing and `prefix c` land in the pod;
- `prefix (`, `)` and `B` move either client in and out of `desk`;
- `prefix w` in `desk` opens the Mac's session tree;
- `prefix d` in `desk` detaches that client only, and the pod keeps its
  connection;
- true colour and OSC 52 reach the terminal;
- with the pod down, `desk` stays and shows the retry line.

carman repeated the earlier version against the real pod.

Rejected: a key that hands the terminal from the Mac's tmux to the pod's
(`detach-client -E`) — close, but not a session in the list; and plain
nesting, which reaches the pod only through a doubled prefix.

Known: the key table covers letters, digits, punctuation, C-letters and the
named keys, and a prefixed key outside it is dropped; on the Mac too, any
program in any pane may now set the clipboard; a server started before the
switch has no `desk` until it restarts or sources its configuration; and on
a Mac without the pod the loop retries every 5 seconds.

*2026-11-23:* the reading split moved into the pod, and the pod's Claude Code
takes Alex's preferences. Both were Alex's reports; carman found the causes.
- `prefix g` exists off the Mac too: there it renders tmux's newest buffer
  (`tmux save-buffer -`), where copy mode's yanks and Claude Code's `/copy`
  land, instead of the clipboard. glow and `glo` are in the pod's tree, and
  glow's config is at `~/.config/glow/glow.yml` there. In `desk`, `g` is no
  longer one of the Mac's keys; it goes to the pod like `e`. Why: the Mac's
  split was a pane of the Mac's tmux, and `h`/`j`/`k`/`l` go to the pod, so
  it could not be reached. The scratchpad never had the problem, being the
  pod's own pane. Rejected: making the pane keys the Mac's while `desk` has
  a split, since a session's panes should travel with its pod, and sessions
  are moving to a pod each. Given up: in `desk`, `g` shows the last copy
  made in the pod, not one made on the Mac.
- `agentHome.claudeSettings` (`modules/home/agent.nix`): keys agent-home-link
  writes into `~/.claude/settings.json` at each start, over what the file
  holds: `editorMode` vim and `theme` dark-ansi, as on the Mac. The file
  stays a real one: carman's start merges its own keys after this and keeps
  what is set, and the harness rewrites it (D13). A file that is not JSON is
  left alone. The declared value wins, so a change made with `/config` in
  the pod lasts until the next start. The Mac's file stays the harness's
  (D13), so a preference changed there reaches the pod by an edit here.
  Model and effort are carman's choice, not the shell's, and are not set.

*2026-11-26:* only the default tmux server makes `desk`
(`%if "#{==:#{b:socket_path},default}"`). A server on its own socket
(`tmux -L NAME`, as carman's host-session trial started) reads the same
configuration, so it made a second `desk`. Both attached from the same place
(`HOST:tmux:desk:0.0`), and the pod's attach hangs up the earlier client from
that place. Each loop took the other's client, and Alex saw `[lost tty]` and
the retry line about every 10 seconds. A `-L` server now has no `desk`.
Tested on tmux 3.7b with scratch servers on sockets named `default` and
`trial`.

*2026-11-27:* the `desk` session is retired, at Alex's word: "it was an
ugly fix for when we didn't have a message system". Each of its sessions is
a `carman go` window (D47), `desk/NAME`. The loop, the `desk` command and
both key tables are gone. `set-clipboard on` stays, for those windows.
- The sessions stay where they were, as sessions of carman's agent `desk`
  in its standing pod, which nothing ties to an attached client.
- carman's `scripts/deploy.sh devvm agent attach desk` still attaches to
  the pod's whole tmux, the way in when the dispatcher or `carman go` is
  broken (carman's RECOVERY.md). The pod's status bar stays for that.
- A tmux server started before the switch keeps its `desk` session until
  it is killed (`tmux kill-session -t desk`). That ends only the Mac's
  client there.

## D39 — Postgres and Redis run in the dev VM's cluster *(2026-11-22)*

**Decision.** The services the work code expects at their default ports run
in the k3s cluster's `services` namespace, declared by the guest
(`modules/nixos/devvm/services.nix`, `devvm.services.enable` in the `devvm`
role set): one Postgres and one Redis, each a StatefulSet with a local-path
volume and a LoadBalancer service on 5432 and 6379. lima forwards both to the
Mac's 127.0.0.1, so the work code keeps `localhost:5432` and `:6379`. The Mac
keeps the clients, `PGHOST=127.0.0.1` so `psql` with no arguments still
works, and a nightly `pg_dumpall` into `~/code-shared/postgres-dumps`
(`modules/darwin/devvm.nix`, on when the guest has the services). Supersedes
D24.
The agent pod's shell (D38) has `psql` and `redis-cli` too, with `PGHOST`
at `postgres.services` and `PGUSER` alexm, as on the Mac.

**Why.** D24's own condition for revisiting: the cluster has always-on
workloads and the VM is kept up by launchd (D36). Alex's cue was the finding
that anything in the VM reached the Mac's Postgres as a superuser through
lima's gateway; the servers belong with the other services, and nothing
needs to be kept from the cluster's pods.

**Why this shape.**
- The images are built here from nixpkgs — Postgres 16.16, PostGIS 3.6.4,
  pgvector 0.8.2, Redis 8.8.4, the versions the Mac ran — and handed to k3s
  through `services.k3s.images`. k3s 1.35 imports an image linked there
  while running, in seconds, and pins it against image garbage collection;
  the pods name it by its Nix hash and never pull. PostGIS is built without
  its JIT bitcode, which referenced clang and LLVM: the server has no JIT,
  and the image went from 759 to 239 MB compressed.
- Trust from anywhere and no passwords, as on the Mac: Alex's call, nothing
  in the cluster is kept away from them.
- Settings: only the initdb locale, `en_US.UTF-8`. The dump names it for
  every database, so the image must carry it anyway, and it gives new
  databases (test suites make them) the collation Cloud SQL has, and
  `english` as the text search default. The Mac's `max_connections = 300`
  was dropped: Alex's call; put it back if a test run says "too many
  clients". Time zone is UTC, as it was GMT.
- No fsGroup: local-path makes each volume 0777 already, and fsGroup's chmod
  at every pod start leaves the data directory group-writable, which
  Postgres refuses (seen on the first restart).
- The image's stop signal is SIGINT, Postgres's fast shutdown; SIGTERM would
  wait for every client to disconnect.
- The dump is the Mac's job, not a CronJob: the guest is shared by both
  work hosts and does not know either one's home directory.

**Moved** by dump and restore, all 89 databases (Alex: everything now,
clean up later): `pg_dumpall | psql` through `kubectl exec`, 64 s, one
error (the `postgres` role already existed), after a trial run of the same.
The final copy, measured against the Mac before the switch stopped it: the
same databases, owners, collations and roles; the same 13,778 tables,
views, indexes and sequences; the same row count in every one of 3,475
tables (4,141,768 rows) and the same value in every sequence. Extensions
come back at the image's versions. Redis started empty: Alex's call, 11 keys
of queue state. The first nightly dump, run by hand: 31 s, 193 MB.

At the cutover the Services existed before the Mac's servers stopped, so
lima's binds failed and were never retried (DEVVM.md, When it breaks);
recreating the two Services fixed it. A tmux server from before the switch
hands new panes its old environment, without `PGHOST`, until it restarts.

**Known, and left alone.**
- lima's forwards are IPv4 only, and macOS resolves `localhost` to ::1
  first; a client that tries ::1 alone fails. Node (20 and later) and Java
  fall back to 127.0.0.1.
- The Mac's old data directories, `~/.local/share/postgresql/16` and
  `~/.local/share/redis`, stay until deleted by hand.
- A volume is deleted with its claim (local-path's policy); deleting the
  StatefulSet keeps it.
- k3s pins every image it imports, so the kubelet never collects a
  superseded one: `devvm-services-images` removes the `devvm.local` tags the
  manifests no longer name, at each rebuild. By name, with `ctr`: `crictl
  rmi` deletes every tag of an image, and in testing took the current Redis
  image along with a stale tag. k3s does not import a file again once it
  has, so that image went back by `ctr images import` and a pin label.

## D40 — Agents build images through a daemon and a registry of their own *(2026-11-22)*

**Decision.** Agents in the cluster build with `buildkitd-agents`
(`modules/nixos/devvm/agent-builds.nix`, `devvm.agentBuilds.enable` in the
`devvm` role set), not with the daemon the Mac's `docker` uses. Its socket is
`/run/buildkit-agents/buildkitd.sock`, owned by group `agent-builds`
(gid 10100); its worker is k3s's containerd in the namespace `agents`. Images
are pushed to a registry on the node, distribution on `127.0.0.1:5050`, and
pods name them `localhost:5050/NAME:TAG`. The Mac's daemon gets an explicit
build-cache cap of 25 GB.

**Why.** Alex's terms: a separate daemon and registry that do not clash with
the cluster's images, a guard against unbounded growth, and disk left for the
agents. The Mac's daemon writes to `k8s.io`, the namespace the kubelet runs
images from, so a client of it could overwrite any tag the cluster starts,
system pods included: in effect root on the VM.

**Why this shape.**
- One containerd, another namespace: the layers are shared (a base image
  already in the store is not downloaded again, measured), the image names
  are not, and the kubelet reads only `k8s.io`.
- The registry listens on the node's loopback: the daemons push to it and
  k3s's containerd pulls from it, and no pod reaches it. BuildKit and
  containerd both speak plain HTTP to localhost; k3s needed no registry
  configuration (measured).
- The socket's directory is 0770 and the socket 0660, both group 10100. A pod
  joins the group as a supplemental group and mounts the directory by
  hostPath, which a daemon restart does not invalidate. The path is
  nerdctl's convention for a namespace's daemon.
- The daemon's state is on the state disk, beside the layers, because
  BuildKit measures `minFreeSpace` on the filesystem of its own directory.
  The same mistake set the Mac's daemon's defaults: shares of the 59 GB OS
  disk, 47 GB max and "12 GB free" measured on the wrong disk.

**Caps.** The agents' build cache: 10 GB, and 15 GB kept free on the state
disk. The `agents` namespace's image records: all pruned daily, since builds
are meant for the registry. The registry: daily, tags not pushed for seven
days go, then older ones while it is over 15 GiB, then its garbage collection
(`agent-builds-prune`, with the registry stopped). The Mac's daemon: 25 GB,
which freed nothing on the day: of the 50 GB its cache reported, 47.3 GB were
layers shared with images in the store, and a prune to 25 GB removed nothing.
The disk (84%, 20 GB free, 2026-11-22) is images: 94 untagged, nearly all
superseded builds from carman's deploys, beside 15 `carman-agent` and 7
`agent-base` tags.

*2026-11-28:* a manifest a workload names by digest is held through the
registry's garbage collection by a tag of its own (`held-` and 12 hex
digits of the digest), removed after it. `--delete-untagged` takes every
manifest no tag points at, and since carman ce27df4 a trial's images have
one tag each that moves with every build while the trial runs them by
digest. Tested on a copy of the tag records with the blobs mounted
read-only, garbage collection as a dry run (distribution 3.1.1), with the
unit's own script: untagged, a named manifest was eligible for deletion;
held, it was marked, an unnamed untagged one still went, and no held tag
was left.

**Measured** with a throwaway daemon and registry, since removed: as uid
10001 without group 10100 the socket refused the connection, and with it a
build pushed `localhost:5050/probe:1`; a pod pulled that image in 28 ms and
ran it; nothing appeared in `k8s.io` but the pulled copy. The new daemon
config parses on BuildKit 0.30.0, and the Mac's daemon accepts its config
file beside its flags.

**Known, and left alone.**
- RUN steps run on the node's network, as on the Mac's daemon: they reach
  the internet without carman's proxy, and loopback services on the node and
  the Mac. A CNI network for this daemon is the follow-up if that matters.
- One registry for every agent: any client can push over another's tag
  under `localhost:5050`.
  *2026-11-24:* both mattered once carman's own images, which its agents
  start from, moved into this registry; D45 closes them.
- lima forwards the registry to the Mac's 127.0.0.1:5050, as it does every
  guest listener.
- An image dropped from the registry stays on the node while `k8s.io` holds
  the pulled copy; the kubelet's image GC removes unused ones at 80 %. A
  tag that any workload names is never dropped, so what the kubelet frees
  comes back by a pull.
  *2026-11-27:* an image that is only ever built on, never run, such as
  carman's agent base, looks unused to the kubelet and goes first. That
  base went at 21:54 UTC, when the disk reached 80 %. An image labeled
  `io.cri-containerd.pinned=pinned` (`k3s ctr -n k8s.io images label`) is
  pinned in the CRI and the kubelet skips it, as it does the pause image.
  Labeling it, and removing a superseded one, is up to whoever builds it.
- The pod's side — the hostPath, the supplemental group, a `buildctl` 0.30
  client — is carman's.

**What grows, and what bounds it** *(audit, 2026-11-22)*. On the state disk:
build caches (25 and 10 GB, above), the `agents` namespace and the registry
(daily), the services' images (`devvm-services-images`, D39), build records
(a week and 100 per daemon; unset, the Mac's daemon held 166 records from
three days, about 5 MB a day), images in `k8s.io` (the kubelet, 80 % to
70 %), old k3s versions' binaries (`k3s-data-prune` at each k3s start,
about 290 MB a version), and the cluster's volumes, which nothing bounds: agents' homes and
Postgres grow with use, and `devvm-doctor` warns at 90 %. carman's finished
jobs expire (its CronJobs keep 5 to 7 runs, its jobs 3 days). On the OS disk:
the Nix store (weekly, 14 days, and a 5 GiB floor), the journal (journald's
own 10 % or 4 GB), pod logs (kubelet rotation). Postgres's WAL stays at
`max_wal_size`, 1 GB: no slots, no archiving. On the Mac: lima's
`ha.stderr.log`, which the agent opens itself and writes at debug level
whatever it is told: four lines per proxied connection and one per
ten-second time sync, 6 to 15 MB a day of VM uptime, most of it
`devvm-doctor`'s own probes of every forward every 120 s. It starts again
at each VM start, and while the VM runs `devvm-run` caps it: hourly, past
64 MiB on disk, the last 16 MiB go to `ha.stderr.log.1` and the file is
emptied in place. The agent writes on at its old offset, so the file keeps
its length with a hole in front (read it with `tail` or `grep -a`); APFS
leaves a hole only for gaps from about 16 MiB and zero-fills smaller ones,
hence a cap well above that (measured, 2026-11-22). A filter on
`devvm-run`'s output never sees these lines (tried, reverted). The nightly
dump replaces itself, and the Mac's Nix store is collected as the guest's
is.

## D41 — carman's memory is backed up daily into a git repository in ~/code-shared *(2026-11-22; retired 2026-11-25)*

**Temporary.** Backups are carman's to make (D42). This job bridges until
carman's own nightly job writes to the object store and has passed a
restore carman has compared; then it and `~/code-shared/cmem-library.git`
are deleted, not moved.

**Decision.** `cmem-backup` (`modules/home/work.nix`), a launchd agent at
05:00, fetches the whole memory library, every note with its history, into
the bare repository `~/code-shared/cmem-library.git`. It takes the library
with `cmem backup`, as the laptop role, and fetches the bundle only after
`cmem restore` has made a library of it.

**Why.** Alex: as for Postgres (D39), a daily copy in the shared directory,
but with history rather than a file replaced, so it can be pulled and pushed.
The library is a git repository already (carman's DESIGN.md: every write is
a commit, and "a remote is the backup"), and `cmem backup` hands it over
whole; fetching that into a repository keeps every day's state for the cost
of the new objects. carman's RECOVERY.md had no automatic backup.

**Why this shape.**
- From the Mac, through the service's own export and the token the Mac
  already holds (D35): nothing changes in carman, nothing reaches into its
  pod.
- Bare, with `main` as its head: a remote to clone, pull or push.
- Proven before it is kept: `cmem restore` must succeed, as carman's own
  backup script requires.
- If the library's history was started again (RECOVERY.md's way out of a
  damaged repository), the fetch is not a fast-forward. The old heads are
  kept under `refs/before/STAMP/` and the new history is fetched; tested on
  a copy, with all 331 old commits still reachable.
- 05:00 local, after the dreamer's 03:17 run.

**Measured.** The first copy, by hand at 10:13 UTC, before that night's
dreamer: 240 current entries, 331 commits, 904 KB, restored to a library of
240 entries, `git fsck` clean.

**Known, and left alone.**
- It needs the laptop token in the login keychain (`keychain-sync`) and the
  VM up; launchd runs a missed run at wake. A failure is a line in
  `~/Library/Logs/cmem-backup.log` and nothing more.
- The copy is on the Mac's disk only. The desk pod mounts `~/code-shared`, so
  its agents can read the copy, as they can read the memory itself.

*Retired 2026-11-25*, at Alex's word, after carman's own backup had run
nightly on 2026-11-23 and 24 and passed its compared restore; its newest
snapshot was from 01:15 UTC that day. The job, its launchd agent, its log
and `~/code-shared/cmem-library.git` were deleted. The agent was unloaded
by hand first, since home-manager could not have (D44).

## D42 — This repository is the platform; carman is the agents' system *(2026-11-22)*

**Decision.** Alex: this repository provides the supporting infrastructure
and his user configuration; carman is concerned with the agentic platform,
and should deploy on a cloud cluster with the same function, credentials
apart. So, here: the VM and the cluster, storage (volumes, and the object
store, D43), the build daemon and registry, the forwards to the Mac,
keep-awake and restarts, the keychain copies the Mac's sessions read, and
Alex's shell for interactive sessions (`agent-home`, D38), whose source of
truth stays here. carman's: everything agents rely on and everything that
knows what its state means: the memory service, backups and restores, the
proxy and its sign-ins, sessions, the sandbox, notices.

**The interface is values.** carman is handed addresses, socket paths, a
group id, an image reference, a bucket, and keeps them in its own local
values; neither repository reads the other's internals. This repository
takes carman's flake only for the `cmem` client in Alex's own shell.

**Exceptions, and their end.** Postgres and Redis (D39) stay here as
special cases; they move to carman once the object store is stable, with
their dumps. `cmem-backup` (D41) is logic on the wrong side, kept only as a
bridge.

## D43 — The cluster's object store is versitygw on the Mac *(2026-11-22)*

**Decision.** An S3 endpoint for the cluster, served from the Mac
(`modules/darwin/objects.nix`, work hosts): versitygw over
`~/.local/share/devvm-objects`, a launchd user agent on `127.0.0.1:7070`,
reached from pods at `192.168.5.2:7070`. `devvm-objects-bucket NAME` makes a
versioned, admin-owned bucket and a key that may read, write, list and
delete objects, and nothing more; the key's secret is in the login keychain.
`devvm-objects-expire` removes a replaced version 30 days after its
replacement. The first bucket is carman's, for its restic backups (D42).

**Why S3.** It is what a cloud gives (S3, or GCS natively or through its S3
interface), so carman's job differs between the Mac and a cloud by an
address and a credential. Set aside: volume snapshots (need a
snapshot-capable CSI driver, and here sit on the disk they protect), a git
remote (the memory only), a host directory (no cloud equivalent), restic's
own `rest-server` (append-only, but for restic alone), COSI (alpha).

**Why on the Mac.** Outside the VM's disks and every directory the VM
mounts: a VM rebuilt from nothing loses nothing, no pod can touch the files,
and the store is up while the VM is down, when a restore needs it. lima's
gateway already delivers the cluster's connections to the Mac's loopback
(checked from a pod).

**Why versitygw** (tried against each, 2026-11-22). One 53 MiB process and
one port; every object a plain file, readable with the service down; a
bucket policy that names the key, enforced (refused: deleting a version,
suspending versioning, changing or deleting the policy, deleting the
bucket); restic init, backup, prune and check clean; a bucket wiped with
the key restored by the admin, byte for byte. It has no lifecycle rules,
hence the expiry job. SeaweedFS 4.36 does have them, but is 196 MiB, nine
listening ports, its own volume files, and refused a policy naming a key
(only `"*"` held). MinIO's community edition is archived with unpatched
CVEs; Garage has no versioning and no macOS build in nixpkgs; RustFS
reached 1.0 in September 2026 and is not in nixpkgs.

**Shape.**
- Buckets belong to the admin, never to their key: a key that owns its
  bucket can delete the policy that limits it (tried).
- Expiry counts from the replacement, not from the write: by write time a
  wipe would take a restic repository's old packs at the next run.
- Secrets reach `security` and curl on stdin, never a command line. The
  store keeps the buckets' keys in `iam/`, as any S3 server must to check a
  signature; the directory is 0700.
- `--fsync`: an acknowledged backup is on disk. `--quiet`: versitygw
  otherwise logs a line per request, which nothing would bound.
- `devvm-doctor` reports the store when it does not answer.

**Known.** The store is on this Mac's disk only: Time Machine has no
destination here, so losing the Mac loses the backups with it. Alex: no copy
off the Mac for now (2026-11-23).

**Image GC at 80 %** *(2026-11-23)*. The kubelet frees unused images from
80 % of the state disk to 70 %, down from 95 % to 90 %, which kept a node-only
image a CronJob runs between its runs but left 6 GB for volumes; at 85 %
images and build cache held 94 of the disk's 102 GB used, volumes 4.4. The
high mark could come down once carman's pods named their images in the
registry (`CARMAN_REGISTRY=localhost:5050`), from which a freed image is
pulled back, and the registry prune keeps every tag a workload names. An
image built or pulled on the node only, by nerdctl, goes once no pod runs
it; `nerdctl pull` again.

## D44 — Launch agents go through nix-darwin until home-manager has the macOS 15 fix *(2026-11-23)*

**Decision.** A new launch agent is declared with nix-darwin's
`launchd.user.agents`, as the VM, the object store and the Postgres dump
are, not with home-manager's `launchd.agents`. The one home-manager agent,
cmem-backup (D41), was reloaded by hand when its plist changed, until it was
retired on 2026-11-25; none is left.

**Why.** home-manager's release-26.05 stops an agent with
`launchctl bootout --wait`. launchctl before macOS 26 has no `--wait` and
answers "Unrecognized target specifier" (measured on 15.8.1). The new plist
is installed anyway and its bootstrap fails, since the old job is still
loaded (I/O error 5); the next switch finds the plist current and skips it.
The old job runs on until logout, from a store path nothing keeps from
garbage collection. A removed agent goes through the same bootout and then
loses its plist, so it stays loaded too. Upstream fixed it on master on
2026-07-02 (#9587: `--wait` on macOS 26 and later only), with no backport
to 26.05. First seen when a carman bump changed cmem-backup's plist.

**Rejected.** An activation step that does home-manager's reload before it
does: about thirty lines copied from home-manager, for one temporary agent.
Patching the input: an import from a derivation at every evaluation.

**By hand.** A changed agent, after the switch:
`launchctl bootout gui/$UID/org.nix-community.home.NAME`, then
`launchctl bootstrap gui/$UID ~/Library/LaunchAgents/org.nix-community.home.NAME.plist`.
A removed one: the bootout alone.

**Revisit when.** The pinned home-manager carries #9587, at the 26.11
train or by a backport; then home-manager's agents are usable again.

## D45 — An owner's images take its key; agents' builds get a network of their own *(2026-11-24)*

**Decision.** The agents' registry (D40) sits behind nginx, on every address
at port 5050: `localhost:5050` on the node as before, `10.42.0.1:5050` for
pods. distribution itself listens on a unix socket only nginx can open.
Reads are open to all. Writes are open too, except to an owner's
repositories (`NAME`, `NAME-*`, `NAME/*`, for each name in the guest's
`devvm.agentBuilds.registryOwners`; today `carman`), which take that owner's
key. `devvm-registry-key OWNER`, on the Mac, keeps the key in the login
keychain as `devvm-registry-OWNER` and writes only its hash into the guest
(`registry-auth/OWNER.htpasswd` on the state disk), both on stdin. The
agents' BuildKit daemon runs each RUN step on a bridge of its own,
`10.89.0.0/24`. `agent-builds-network` lets those steps reach the internet
and lima's DNS, and nothing else: not the node, the pods, the services,
lima's network (the Mac's loopback is behind its gateway), other private
ranges, or IPv6 at all.

**Why.** carman's agents start from carman's images in this registry, and
its scheduled job (`agent-warm`) has to push there from a pod. Measured
before this change:
- every agent pod mounts the BuildKit socket, and BuildKit pushed to the
  registry with no credential, so any agent could replace the image all
  later agents start from;
- a RUN step ran in the node's network namespace: it read the registry, got
  an answer from the Mac's object store, found Postgres open, and had the
  internet without carman's proxy;
- network policies take effect a few seconds after a pod starts: a pod in
  `sandbox` reached the API server, the node and the Mac at start and was
  blocked 15 s later. A policy cannot be what keeps pods off the registry.
So the check is in the registry, on every path in, and the builds are taken
off the node's network, where they could otherwise capture the key in
transit. Alex's model: a pod carman gives the key to may write carman's
images; no other pod, inside or outside the VM, can. The key is carman's to
hand out: a Secret in namespace `carman`, which agents can neither read nor
start pods in (checked), and `sandbox` enforces baseline pod security, so an
agent's pod cannot reach the node's files or network. What runs as root on
the node, or as the cluster's admin, is above all of this: this Mac and Alex.

**Shape.**
- One location per owner in nginx, `auth_basic` with that owner's file
  alone under `limit_except GET HEAD`, so only the owner's key passes. Its
  file starts empty, which refuses every write until a key is installed.
- A ping (`GET /v2/`) without credentials gets 401 Basic: crane decides
  from the ping whether to send credentials at all. containerd and BuildKit
  do not ping, so anonymous pulls and pushes are unchanged.
- The request reaches distribution as sent: a decoded `$uri` could carry a
  line break into it (gixy's finding). nginx checks the normalized path, and
  distribution cleans paths the same way, so a path that differs between
  the two fails closed.
- The build filter is in raw PREROUTING, on the bridge's interface, so it
  sees the address a build asked for before a Service's is translated, and
  a forged source address does not escape it. Allowed: lima's DNS (port 53
  on 192.168.5.2). Dropped: 0/8, 10/8, 100.64/10, 127/8, 169.254/16,
  172.16/12, 192.168/16, 224/3, and all IPv6 from the bridge.
- Builds reach the internet directly, as builds on the Mac do: Alex's call.
  BuildKit's own pulls and pushes are the daemon's, on the node's network.
- nginx logs each write with its user (`journalctl -t registry_writes`).
  Its own tag: distribution logs every request, reads too, without the user,
  as `registry`.
- On the work Macs the `docker` wrapper carries carman's key for
  `localhost:5050` (`devvm.registryAuth`, D23), read from the keychain per
  call, so carman's deploy pushes from the Mac without handling the key.

**Rejected.**
- A network policy keeping `sandbox` off the registry: the start-up window
  above, and agents push through BuildKit anyway.
- zot, which has per-repository rules built in: not in nixpkgs.
- distribution's own htpasswd: all or nothing, so the node's pulls and the
  agents' own builds would need a key too.
- Builds through carman's proxy: Alex preferred direct, like the Mac's.

**Measured** on a throwaway registry and nginx from the generated configs,
with a throwaway key:
- crane and BuildKit pushed to `carman-agent` and `carman/x` with the key
  and were refused without it or with a wrong one; a delete was refused
  without it; reads, writes to other repositories, and k3s's containerd's
  pull needed none.
- `..`, `%2F`, `%2D` and doubled slashes in a raw path all got 401; an
  encoded line break got 404 and changed nothing.

On a throwaway BuildKit daemon in the same bridge mode, behind the generated
filter, a RUN step:
- resolved names and fetched from the internet;
- could not reach lima's gateway beyond DNS, the node, the pods' gateway,
  the API server's service, Postgres, Redis or its own bridge's gateway;
- got no IPv6 answer from the node.

**Known, and left alone.**
- The key crosses the node in plain HTTP. Only root on the node can see it
  there now.
- Any agent can still push over another agent's tag outside an owner's
  repositories, as in D40.
- A guest from before D45, or a new state disk, has no key hashes:
  `devvm-registry-key OWNER` puts the same key back.

**Revisit when.** Another owner needs repositories of its own (add it to
`registryOwners`, then run the key command), or carman moves to a cloud
cluster, where the registry is the provider's and the key is a workload
identity.

*2026-11-27:* RUN steps use a resolver of their own, CoreDNS on the bridge's
gateway (`agent-builds-dns`, `10.89.0.1:53`), in place of lima's DNS, which
they can no longer reach. It forwards to lima and answers AAAA with nothing.
lima's resolver returns IPv4 only and answers every AAAA query with
SERVFAIL, even for a name with no IPv6. musl then fails the whole lookup,
so `apk add` in an Alpine RUN step failed while A records resolved. carman's
platform agent found it. The cluster's CoreDNS gets the same rule through
`coredns-custom`, for musl pods. A running CoreDNS does not reload an
imported file, so a change to it takes `kubectl -n kube-system rollout
restart deploy/coredns`. Rejected: lima's `hostResolver.ipv6`. lima
says IPv6 needs a vmnet interface, which this instance does not have, and
the change needs a VM restart.

## D46 — The Mac's sessions are a place in carman's messaging *(2026-11-26)*

**Decision.** A session started through the shell's `claude` function is a
session of carman's messaging place `host` (carman ADR 0049). carman's
agents see it as `host/DIRECTORY`. It can write to any agent and start an
agent's run, and answers reach it between tool calls, or by waking it when
it is idle. It is installed the way the memory is (D33), as Alex asked
("can we treat it similar to cmem? it's a hook into carman from the local
session, possibly temporary"):
- carman's flake exports the hooks as `dispatcher-claude-code-settings`,
  calling the binary by its store path. `modules/home/work.nix` merges
  them with the memory's into the one file `claude --settings` takes. The
  binary is on PATH too, because an agent runs it by name.
- The service is the dispatcher's LoadBalancer at 127.0.0.1:8379,
  forwarded like the memory's 8377. Nothing in the VM changed.
- The allow-list carman ships (`dispatcher send`, `reply`, `peers` and the
  rest) is in, by Alex's choice, so sessions message agents and start their
  runs without a prompt.
- The host token is a keychain copy, `dispatcher-host-token`, of
  `op://Private/carman dispatcher/host` (D35). Without it the hooks do
  nothing and say nothing.
- A `claude -p` run gets no idle listener. Before carman's 871b86d, a
  `claude -p` run with the hooks on (Claude Code 2.1.326) had not exited
  after 90 s, held by the listener; with the hooks off it took 5 s. The
  hook now reads the harness's own sign of an unattended run
  (`CLAUDE_CODE_SESSION_ATTENDED=0`, entry point `sdk-cli`), so the wrapper
  does nothing for it.

**Who can write to a session here.** An agent may write to one only to
answer it: `dispatcher.host.writtenBy` is empty. A message marked as the
owner's is presented to the session as Alex's own word. The owner token is
in the dispatcher's pod and its Secret. On 2026-11-26 no service account in
`carman`, `sandbox` or `services` could read that Secret, exec into a pod
or create one.

**Known.**
- All of the Mac's sessions share one token, so the dispatcher does not
  check which session a caller is (ADR 0049).
- The idle listener lasts 14 days (23 hours before carman's bbb5f2c). A
  session idle for longer gets its messages at its next turn.
- `DISPATCHER_HOOK=off` or `CMEM_HOOK=off` keeps one session out. To take
  messaging out, drop `dispatcherSettings` from the merge.

**Revisit when.** carman's builder agent gets rights over the installation's
namespace (approved, not yet built). It could then read the owner token and
send to these sessions as Alex. Also revisit when a second machine joins the
place, since it would share the token and the session names.

*2026-11-26:* Alex decided that the owner's key stays off the cluster. carman
takes it out of the dispatcher's Secret and pod before the builder gets
rights over the namespace, so no pod can send as Alex.

*2026-11-27:* done in carman's bbb5f2c, which is deployed. The dispatcher
keeps only the token's SHA-256, and the token is in carman's
`.local/dispatcher-owner.token` on the Mac. The host token kept its value.
Pinned at e648284.

*2026-11-28:* carman's watcher for the place runs here (carman d632b4b, ADR
0076). The user agent `org.nixos.dispatcher-attend` runs `dispatcher attend`
with the host token, read from the keychain at each start. The sessions'
`SessionStart` hook records each harness's process under
`~/.local/state/dispatcher/harness`. The watcher tells the dispatcher a
session has ended once that process has gone, within about 20 s instead of
the day's rule. It opens nothing, and no notice command is set: Alex's
agents reach him through Slack.
- After `keychain-sync` changes the host token, restart the watcher:
  `launchctl kickstart -k gui/$UID/org.nixos.dispatcher-attend`. Its log is
  `~/Library/Logs/dispatcher-attend.log`.
- The address, the place and the token's item are in
  `modules/dispatcher-host.nix`, read by the hooks and by the watcher.
- Tested before the switch: the new hook, run from a session's shell,
  recorded that session's `claude` (process id and start time, as `ps`
  gives them). The wrapper, started with only `HOME` and `USER` in its
  environment, reached the dispatcher with the host token, attended, and
  ended with 0 on SIGTERM.

## D47 — `carman go` on the Mac: a window of Alex's tmux for each agent session *(2026-11-27)*

**Decision.** `carman` on PATH is carman's program (`pkgs.carman.carman`,
carman ADR 0057) behind a wrapper in `modules/home/work.nix`, which sets it
up for this Mac:
- the cluster's context and namespace;
- the dispatcher's address;
- the host token from the keychain (`dispatcher-host-token`, D46) when the
  environment has none;
- carman's checkout, for kept job conversations;
- the path of the owner's token in that checkout
  (`.local/dispatcher-owner.token`, never its value), for the owner's
  commands;
- the sandbox's namespace, for `carman top`.

Outside tmux the wrapper simply runs the program. Inside tmux,
`carman go [NAME]` opens a window named for the session, or selects the one
already open, running `carman go --keep NAME`. The program resolves the
name (`--print`), so this repository never repeats its rules. `prefix G`
opens the picker as a popup.

Alex decided this on 2026-11-27, through carman: one command that lists the
sessions, those waiting on him first, and puts him in one, with a window of
his own tmux for each.

- A window closes when Alex leaves the session (exit 0). When the attach
  fails, the window stays open showing the error. `--keep` retries a
  dropped connection. Closing the window ends the attach, and the pod
  removes its view.
- A window is named by the session's address (AGENT/NAME), with `.` and `:`
  replaced by `-`.
- The pod's view has no prefix and no status line, so every key except this
  tmux's prefix reaches the session.

*2026-11-27:* the `desk` session is gone (D38). Its sessions are `carman go`
windows like any other (`desk/NAME`).

*2026-11-28:* `carman go --new NAME [--in AGENT] [--dir DIR] [--model MODEL]`
(carman d64b6db) opens a session in a standing agent's pod. Inside tmux
the wrapper gives it a window of its own, as for `carman go NAME`, named
`AGENT/NAME` when `--in` names the agent and `NAME` otherwise. Without
`--in` the program asks for the agent in that window; leaving the question
(status 130) closes the window through a `pane-died` hook. A refused name
stays on screen.
- The wrapper runs the program as the pane's own process, by `exec`, so
  the `pane-died` hook reads the program's own status. Before carman
  52494f9 that was also what made a closed window end its view at once:
  under a shell, closing the window hung up the whole process group, the
  heartbeat's `kubectl` died before the program could tell the pod it was
  leaving, and the view waited out the 90 s timeout. 52494f9 starts that
  `kubectl` in a process group of its own.

*2026-11-30:* pinned carman 1981596. Going to a session now marks its
messages read (carman 3f9f941, 6e19da9). That, `carman status`, `plan` and
`inbox` need the owner's token, so the wrapper names its file in
`CARMAN_OWNER_TOKEN_FILE`; the program reads it only for those commands.
The previous pin, f0f0202, marked nothing read, and the wrapper named no
owner's token. `carman top` (carman 0621a9d) shows the sandbox beside the
installation; `CARMAN_SANDBOX` names its namespace. Since carman 9926b6e,
`carman go` attaches to a kept conversation already open in a resume pod
instead of failing on it, `--keep` waits out a pod's restart, and an error
stays on screen until a key is pressed.
- So the window for an existing session no longer keeps its pane after a
  failed exit: the program's own pause already held the reason, and the
  dead pane after it was a second thing to close.
- A `--new` window keeps it. The program reports a misspelled option
  before its pause, so without the dead pane that window would close
  without a word.

*2026-12-01:* pinned carman 93593dc. `carman go` to a standing agent's
session that was closed (its harness quit, then the shell left in its
window) opens the conversation again in its pod before the view, where
before it refused for want of a window, and `--keep` retried that for five
minutes.

*2026-12-02:* a session's pane carries its target as the pane option
`@carman`, and `carman go` finds it by that before the window's name, so a
session joined into another tab (`prefix a`, D30) is still gone to, not
opened a second time. A window from before the tag is still found by its
name, but is not tagged then: in a split window the name does not say
which pane is the session's.

**Tested** on 2026-11-27:
- The wrapper, against a stub of the interface in a throwaway tmux server:
  opening, reusing, a dotted name, opening from `desk`, an unknown name, a
  failed and a clean exit, and outside tmux.
- The real program at carman 12af982: listing, resolving a name, and an
  unknown name.
- The real program at carman's 8c2b236, against the deployed pods, in a
  throwaway server running this
  configuration with a real client attached:
  - a window shows the session, with no status line from the pod;
  - `prefix c` opens a window of this tmux, not the pod's;
  - typed text reaches the session;
  - two windows show two sessions of one pod at once;
  - killing the attach's `kubectl` reattaches within seconds;
  - closing the window ends `carman` and its `kubectl` within seconds.

  The first try found a bug: `carman` did not end on a hangup, so a closed
  window left `carman`, its `kubectl` and the pod's view running. carman
  fixed it in 8c2b236. 8c2b236 also left a zombie child after each attach,
  fixed in 0e174aa. At 0e174aa an attach and a close leave nothing behind
  on the Mac.
- Pinned carman b52a9d0, with its agent image in the pods, 2026-11-27: a
  closed window's view in the pod was gone within 0.2 s, in both of two
  runs.
- Pinned carman 39e5542 (ADR 0071: a view is a tmux session holding only
  its window), with its image in the pods, 2026-11-27: two windows on two
  sessions of one pod, closed older first (twice) and newer first (once).
  Each window showed its own session throughout, the other's view stayed,
  and each closed window's view was gone within 0.14 s.
- carman d64b6db, 2026-11-28, through the wrapper in a throwaway server,
  against agent-desk-0: `--new` without `--in` and no terminal is refused
  (status 1) and names desk and platform; with `--in desk --model sonnet`
  the window `desk/NAME` shows the harness on Sonnet; the name is then
  listed, and a second `--new` of it is refused; closing the window ends
  its view in 0.28 s and leaves the session running; `carman go desk/NAME`
  finds it again; `/exit` and `exit` end the window with 0 and the
  session.
- carman 52494f9, 2026-11-28, under a shell: a window of a throwaway
  server ran `sh -c "carman go --keep platform/go-trial; sleep 60"` with the
  real `kubectl`. Closing the window ended the pod's view in 0.14, 0.27
  and 0.12 s (three runs). The same check at d64b6db left it for 99.8 s.
- Alex, in his own terminal, 2026-11-27: `prefix G` opens the picker, the
  mouse wheel scrolls the session's history through both tmuxes, copying a
  selection reaches the Mac's clipboard, and `prefix x` leaves the session
  running in the pod.

**Known.**
- A dropped connection leaves its view in the pod for about another 95
  seconds, until the pod's heartbeat timeout (96 s, measured at carman
  1dce5f4). A closed window ends it at once, but only when both the pinned
  program and the pod's image are from carman f48839b or later; with either
  one older, a closed window also waits out the timeout.

## D48 — TLS clients on PATH offer post-quantum key exchange *(2026-12-07)*

**Decision.** A TLS client that macOS ships at `/usr/bin` and that offers only
classical key exchange is shadowed by nixpkgs' build, when it is one that
gets used: `curl` and `openssl`, in `modules/home/pkgs.nix` (Mac only).

**Why.** Recorded traffic can be decrypted once a quantum computer exists, so
key exchange is the part that matters now. Measured on macOS 27.2.1 by
capturing each client's ClientHello on a local listener:

| Client | Offers |
|---|---|
| Apple's networking (URLSession, `nscurl`, Safari) | X25519MLKEM768 first |
| `/usr/bin/ssh` (OpenSSH 10.5) | mlkem768x25519-sha256 first |
| `/usr/bin/curl` 8.7.1, `/usr/bin/openssl` (LibreSSL 3.3.6) | classical only |
| `/usr/bin/python3` 3.9.6 (LibreSSL 2.8.3), `ruby` 2.6, `perl` | classical only |
| nixpkgs curl 8.23, openssl 3.5.9 | X25519MLKEM768 first |

The nixpkgs pair verifies through the endpoint scanner: the shell's
`CURL_CA_BUNDLE` and `SSL_CERT_FILE` name the scanner's bundle (D32), and
api.anthropic.com negotiated X25519MLKEM768 with both.

**Left alone.** ssh, scp, sftp and rsync: Apple's ssh already exchanges keys
post-quantum, and carries the keychain integration. `python3`: Alex runs it
about once in his history, and a nixpkgs python ahead of `/usr/bin/pip3`
would split interpreter and installer. `ruby` and `perl`: nothing here uses
them for the network. Homebrew: its Ruby is nixpkgs' (OpenSSL 3.5), but it
downloads with `/usr/bin/curl`, which it prefers to any `HOMEBREW_CURL_PATH`
(`select_tool` in `utils/tool.sh` reads the suggestion only when its own and
the system's curl are both unusable). What it fetches is public and
checksummed, it sends no credential, and formulae.brew.sh, ghcr.io and
github.com end at the endpoint scanner anyway; a patch to brew would be the
only way, and it is not worth carrying.

**Revisit when.** Apple's curl or openssl moves to a library that offers
ML-KEM (the shadow is then redundant), or python3 comes into real use.

## D49 — unbound serves an expired answer when a fresh one does not come *(2026-12-16)*

**Decision.** unbound keeps answering for names it has cached while the line
is stalled: `serve-expired` (RFC 8767) with `serve-expired-client-timeout:
1800`, so it asks for a fresh answer first and serves the expired one only
when none arrives within 1.8 s; nothing more than four hours past its expiry
(`serve-expired-ttl: 14400`); expired answers go out with unbound's 30 s TTL,
so clients ask again soon. `infra-keep-probing` keeps unbound probing servers
it has marked down, so it does not go on avoiding them after the stall.

**Why.** Measured on `work` over 24 hours (2026-12-15/16): on a slow home line
(about 10–13 Mbit/s), any large download made the router queue for 2–4 s,
and lookups then timed out: 1,833 blocky upstream failures in the 21 samples
over 1 MB/s against 271 in the 66 quiet ones. Full recursion needs several
round trips, each stuck behind the queue, so it fails first; the names that
failed were ones resolved all day (github.com, the registries, the model
APIs). 1.8 s leaves room inside blocky's 5 s upstream timeout. Four hours
rather than RFC 8767's suggested one to three days, because the stalls seen
lasted minutes to about an hour.

**What it costs.** A name whose address moved during a stall is answered with
the old address for a while, which mostly fails as the lookup would have.
Blocking is unaffected (blocky is in front), and the stale data was validated
when fresh. `prefetch: yes` was already on, so no new background traffic.

**What it does not do.** A name not in the cache still needs full recursion
through the queue; the cache is in memory, so a restart empties it. The fix
for the queue itself is at the router (smart queue management). Quad9 stays
what D21 makes it: blocky's last resort when unbound fails, not a forwarder.

**Revisit when.** Stale answers are seen to break something, or the home line
has queue management and blocky's failure count stays near zero under load.
