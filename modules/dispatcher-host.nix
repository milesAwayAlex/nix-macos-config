# This Mac as carman's messaging place `host` (D46): where the dispatcher is
# reached, and the login-keychain item holding the place's token. Read by the
# sessions' hooks (home/work.nix) and the watcher (darwin/work.nix).
{
  url = "http://127.0.0.1:8379";
  place = "host";
  tokenItem = "dispatcher-host-token";
}
