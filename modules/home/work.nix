# Employer-coupled configuration: things that exist only because of the
# employer's platform choices, split out so a consumer of these modules can
# take everything else without them (D17).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # op:// references, `op run` resolves them into spacectl's
  # environment for the length of one command.
  spaceliftEnv = pkgs.writeText "spacelift-env" ''
    SPACELIFT_API_KEY_ENDPOINT=op://Employee/Spacelift/url
    SPACELIFT_API_KEY_ID=op://Employee/Spacelift/username
    SPACELIFT_API_KEY_SECRET=op://Employee/Spacelift/credential
  '';

  # Where the Mac reaches carman's memory service: a LoadBalancer on the dev
  # VM's cluster, which lima forwards to loopback (DEVVM.md, Ports).
  cmemUrl = "http://127.0.0.1:8377";
  # The laptop role's token, as its login-keychain item (D35).
  cmemTokenItem = "cmem-laptop-token";
  # The memory's hooks for Claude Code, as a file for `claude --settings`:
  # they call cmem by its store path and carry no secret. Claude Code's own
  # memory is switched off in the same file, so a session has one memory;
  # its files stay under ~/.claude/projects and come back with `false`.
  cmemSettings = pkgs.carman.cmem-claude-code-settings.override {
    url = cmemUrl;
    disableAutoMemory = true;
    # Added to what a session is told when it starts without memory. The
    # service is on the dev VM, so the VM's own check is the place to look.
    unreachableHint = "Run `devvm-doctor` to see what is wrong with the dev VM that serves it, and the cure.";
  };
  # carman's messaging (D46): this Mac's sessions as its place `host`, with
  # the host token's keychain copy. Without the token the hooks do nothing.
  dispatcherHost = import ../dispatcher-host.nix;
  dispatcherUrl = dispatcherHost.url;
  dispatcherSettings = pkgs.carman.dispatcher-claude-code-settings.override {
    url = dispatcherUrl;
    inherit (dispatcherHost) place;
  };
  dispatcherTokenItem = dispatcherHost.tokenItem;
  # `claude --settings` takes one file: hook lists joined per event, allow
  # lists appended, the rest merged.
  claudeSettings = pkgs.runCommand "claude-code-settings.json" { nativeBuildInputs = [ pkgs.jq ]; } ''
    jq -s '.[0] as $a | .[1] as $b | $a * $b
      | .hooks = reduce (($a.hooks, $b.hooks) | to_entries[]) as $e ({}; .[$e.key] += $e.value)
      | .permissions.allow = ($a.permissions.allow // []) + ($b.permissions.allow // [])' \
      ${cmemSettings} ${dispatcherSettings} > $out
  '';

  # `carman go` (D47): carman's program, configured for this Mac. Inside tmux,
  # `carman go [NAME]` opens or selects a window for the session, running
  # `carman go --keep`, instead of attaching in place.
  carmanGo = pkgs.writeShellApplication {
    name = "carman";
    runtimeInputs = [
      config.programs.tmux.package
      pkgs.coreutils
      pkgs.gawk
      pkgs.fzf
    ];
    text = ''
      prog=${lib.getExe pkgs.carman.carman}
      export CARMAN_CONTEXT=devvm CARMAN_NAMESPACE=carman
      export CARMAN_CHECKOUT=${lib.escapeShellArg "${config.home.homeDirectory}/code/tmp/carman"}
      export CARMAN_KUBECTL=${lib.getExe pkgs.kubectl}
      export CARMAN_DISPATCHER_URL=${dispatcherUrl}
      # The program reads the owner's token from this file only for the owner's
      # commands; the token itself is never in the environment.
      export CARMAN_OWNER_TOKEN_FILE="$CARMAN_CHECKOUT/.local/dispatcher-owner.token"
      export CARMAN_SANDBOX=sandbox
      if [ -z "''${DISPATCHER_TOKEN:-}" ]; then
        if ! DISPATCHER_TOKEN=$(${readKeychain dispatcherTokenItem}); then
          echo "carman: no ${dispatcherTokenItem} in the keychain; run keychain-sync" >&2
          exit 1
        fi
        export DISPATCHER_TOKEN
      fi
      if [ "''${1:-}" != go ] || [ -z "''${TMUX:-}" ]; then exec "$prog" "$@"; fi
      shift
      # A new session (--new NAME) gets a window of its own, named AGENT/NAME
      # when --in names the agent; the window's run has --keep.
      args=("$@") new="" in="" keep=""
      for ((i = 0; i < ''${#args[@]}; i++)); do
        case ''${args[i]} in
          --new) new=''${args[i + 1]:-} ;;
          --in) in=''${args[i + 1]:-} ;;
          --keep) keep=1 ;;
        esac
      done
      if [ -n "$new" ] && [ -z "$keep" ]; then
        target=''${in:+$in/}$new
        sess=$(tmux display-message -p '#{session_name}')
        read -r win pane < <(tmux new-window -d -P -F '#{window_id} #{pane_id}' -t "=$sess:" \
          -n "''${target//[.:]/-}" -- "$(realpath "$0")" go --keep "$@")
        tmux set-option -p -t "$pane" @carman "$target"
        tmux set-option -w -t "$win" remain-on-exit failed
        # Leaving the choice of agent (130) closes the window, as a leave does.
        tmux set-hook -w -t "$win" pane-died 'if -F "#{==:#{pane_dead_status},130}" kill-pane'
        tmux switch-client -t "$win" 2>/dev/null || tmux select-window -t "$win"
        exit
      fi
      for arg; do case $arg in -*) exec "$prog" go "$@" ;; esac; done
      [ $# -le 1 ] || exec "$prog" go "$@"
      status=0
      target=$("$prog" go --print "$@") || status=$?
      if [ "$status" -ne 0 ]; then
        # A cancelled pick (130) closes the popup; an error stays to be read.
        if [ "$status" -ne 130 ] && [ -n "''${CARMAN_POPUP:-}" ]; then read -r -p "(enter to close) " _; fi
        exit "$status"
      fi
      # A session's pane carries its target, so it is found even when joined
      # into another tab (prefix a); an untagged tab is found by its name.
      # A window name may not hold tmux's target separators.
      name=''${target//[.:]/-}
      read -r win pane < <(tmux list-panes -a -F '#{window_id} #{pane_id}''\t#{@carman}' |
        awk -F '\t' -v t="$target" '$2 == t {print $1; exit}') || true
      if [ -z "''${win:-}" ]; then
        read -r win pane < <(tmux list-windows -a -F '#{window_id} #{pane_id}''\t#{window_name}' |
          awk -F '\t' -v n="$name" '$2 == n {print $1; exit}') || true
      fi
      if [ -z "''${win:-}" ]; then
        sess=$(tmux display-message -p '#{session_name}')
        read -r win pane < <(tmux new-window -d -P -F '#{window_id} #{pane_id}' -t "=$sess:" \
          -n "$name" -- "$(realpath "$0")" go --keep "$target")
        tmux set-option -p -t "$pane" @carman "$target"
      fi
      tmux switch-client -t "$win" 2>/dev/null || tmux select-window -t "$win"
      tmux select-pane -t "$pane"
    '';
  };
  # The picker, as a popup of whichever session the key is pressed in.
  carmanGoPopup = "display-popup -E -w 80% -h 60% -e CARMAN_POPUP=1 ${lib.getExe carmanGo} go";

  # Keychain copies of 1Password items, service name to reference (D35):
  # tokens that sessions and unattended runs read without a prompt.
  keychainCopies = {
    # Claude tokens (`claude setup-token`), one per account, for test runs and
    # carman's egress proxy; carman picks which feeds the proxy. Not for sessions.
    claude-token-account-a = "op://Private/Sparelabs Claude API Key/credential";
    claude-token-account-b = "op://Employee/Personal Claude API Key/credential";
    claude-token-account-c = "op://Private/Claude Account C Key/credential";
    ${cmemTokenItem} = "op://Private/carman cmem/laptop";
    ${dispatcherTokenItem} = "op://Private/carman dispatcher/host";
  };
  readKeychain =
    service: ''/usr/bin/security find-generic-password -s ${service} -a "$USER" -w 2>/dev/null'';
  # Refreshes the copies from 1Password; run by hand, one approval.
  keychainSync = pkgs.writeShellApplication {
    name = "keychain-sync";
    runtimeInputs = [ pkgs._1password-cli ];
    text = ''
      copy() {
        local value
        value=$(op read "$2") || return
        case $value in
          *[\"\\]* | *$'\n'*) echo "keychain: $1 has a character this cannot quote" >&2; return 1 ;;
        esac
        # On standard input, so the value is on no command line.
        printf 'add-generic-password -U -s %s -a %s -w "%s"\n' "$1" "$USER" "$value" |
          /usr/bin/security -i
        echo "keychain: $1 updated"
      }
      status=0
      ${lib.concatStrings (
        lib.mapAttrsToList (service: ref: ''
          copy ${lib.escapeShellArg service} ${lib.escapeShellArg ref} || status=1
        '') keychainCopies
      )}
      exit "$status"
    '';
  };
in
{
  home.packages = with pkgs; [
    # `op`. Unfree, so it needs the name allowlisted in the
    # `allowUnfreePredicate` in modules/darwin/work.nix before this module evaluates
    # (D18).
    _1password-cli
    spacectl # Spacelift CLI; the API credentials stay outside the repo
    spicedb # run the permissions database locally for development
    # carman's memory client (D33), from the overlay in
    # modules/darwin/work.nix. On PATH because an agent runs `cmem note` and
    # `cmem recall` by name; the hooks do not need it there.
    carman.cmem
    # Messaging's client: an agent runs `dispatcher send` and the rest by name.
    carman.dispatcher
    carmanGo
    keychainSync
  ];

  # set-clipboard on lets a copy made in an agent's pod, through a `carman go`
  # window, reach the terminal (D38, D47).
  programs.tmux.extraConfig = lib.mkAfter ''
    set -g set-clipboard on
    bind G ${carmanGoPopup}
  '';

  # 1Password is this machine's ssh agent. Two things about the line itself:
  # it is `Host *` because a machine has one agent, and the value is quoted
  # inside the Nix string because the path contains a space and home-manage
  # renders directives verbatim — unquoted, ssh rejects the whole config file.
  #
  # Harmless before the agent is switched on in the app: a socket that is not
  # there is a warning, and ssh falls through to the on-disk keys.
  programs.ssh.settings."*".IdentityAgent =
    ''"~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"'';

  # Bookmarked hosts, generated by 1Password from a URL field on each key item:
  # one `Match Host … User …` block per bookmark, pinning IdentityFile to that
  # key's public half under IdentitiesOnly.
  programs.ssh.includes = [ "~/.ssh/1Password/config" ];

  programs.bash.shellAliases.spacectl = "op run --env-file=${spaceliftEnv} -- ${pkgs.spacectl}/bin/spacectl";

  # `claude` is a function so that claude stays the foreground process and
  # tmux names the window after it. `env` because the native installer owns
  # the binary (D13); mkBefore keeps the ~/.bashrc.local hook last.
  #
  # It gives a session carman's memory (D33) and messaging (D46): hooks
  # through `--settings`, the tokens from the keychain (D35). No memory
  # token, and its hook says so; no messaging token, and that hook is silent.
  #
  # git and gh are told not to prompt: nobody is at a session's terminal.
  #
  # `cmem` at a prompt reads the same token. One already in the environment
  # wins, which is how a trial service is aimed at.
  programs.bash.initExtra = lib.mkBefore ''
    claude() {
      local cmem_token dispatcher_token
      cmem_token=$(${readKeychain cmemTokenItem})
      dispatcher_token=$(${readKeychain dispatcherTokenItem})
      CMEM_TOKEN=$cmem_token DISPATCHER_TOKEN=$dispatcher_token \
        env GIT_TERMINAL_PROMPT=0 GH_PROMPT_DISABLED=1 \
        claude --settings ${claudeSettings} "$@"
    }

    cmem() {
      local token=$CMEM_TOKEN
      if [ -z "$token" ] && ! token=$(${readKeychain cmemTokenItem}); then
        echo "cmem: no token in the keychain; run keychain-sync" >&2
        return 1
      fi
      CMEM_URL=''${CMEM_URL:-${cmemUrl}} CMEM_TOKEN=$token command cmem "$@"
    }
  '';
}
