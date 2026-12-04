# GNU userland, unprefixed, replacing the BSD tools macOS ships (D15).
#
# Scope: the nix profile sits ahead of /usr/bin and /bin in the interactive
# PATH, so these win in shells and everything they spawn — just recipes, git
# hooks, editor subshells. launchd services, GUI apps and anything invoking
# /usr/bin/sed by absolute path still get BSD.
{ pkgs, ... }:
let
  # On macOS, all of coreutils but `arch`: macOS's own `arch -x86_64` runs a
  # command under Rosetta, and GNU's only prints the machine name.
  coreutils' =
    if pkgs.stdenv.hostPlatform.isDarwin then
      pkgs.symlinkJoin {
        name = "coreutils-without-arch-${pkgs.coreutils.version}";
        paths = [ pkgs.coreutils ];
        postBuild = "rm $out/bin/arch";
      }
    else
      pkgs.coreutils;
in
{
  home.packages = with pkgs; [
    coreutils' # also brings timeout and realpath, which macOS lacks entirely
    diffutils
    findutils # find/xargs; also shadows macOS `locate`, which has no GNU database
    gawk
    gnugrep
    gnumake
    gnused
    gnutar
  ];
}
