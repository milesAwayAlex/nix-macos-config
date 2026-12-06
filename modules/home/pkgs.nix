# Staples that need no configuration of their own. Anything carrying config
# gets its own module; this list is the remainder.
{ lib, pkgs, ... }:
{
  home.packages =
    with pkgs;
    [
      cspell # spell-check staple; repo lint jobs shell out to it
      deno # staple runtime: markdown/json formatting and stray TS outside node projects
      fzf
      gitleaks
      htop
      jq
      just
      opentofu # terraform is BUSL/unfree; terraform-ls drives tofu fine
      ripgrep
      shellcheck # also bundled into bash-language-server's wrapper
      shfmt
      sqlfluff # SQL lint/format on the postgres dialect; no SQL language server
      yq-go # mikefarah's yq (the `yq` attr is the unrelated python wrapper)
    ]
    ++ lib.optionals stdenv.hostPlatform.isDarwin [
      # Shadow /usr/bin's LibreSSL builds, which offer only classical key
      # exchange; these offer X25519MLKEM768 first (D48).
      curl
      openssl
      hack-font # terminal font; HM copies it into ~/Library/Fonts/HomeManager
      # The GitHub build of UTM carries no Sparkle updater, so a cask would
      # freeze it as surely as nix does — and nix at least moves it on a flake
      # update. HM links it into ~/Applications/Home Manager Apps.
      utm
    ];
}
