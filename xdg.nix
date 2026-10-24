# XDG base directories, relative to the user's home. dotfiles.nix exports these
# as $XDG_*_HOME, and persistence.nix decides which of them survive reboots.
{
  configHome = ".config";
  dataHome = ".local/share";
  stateHome = ".local/state";
  cacheHome = ".cache";
}
