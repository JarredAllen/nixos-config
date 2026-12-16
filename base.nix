# A base with all the things I want on every system.
{ config, pkgs, lib, ... }:

let
  user = "jarred";
  group = config.users.users.${user}.group;
  home = config.users.users.${user}.home;
  xdg = import ./xdg.nix;

  # "a/b/c" -> [ "a" "a/b" "a/b/c" ], so each level can be created as the user
  ancestorsAndSelf =
    path:
    let
      parts = lib.splitString "/" path;
    in
    lib.genList (n: lib.concatStringsSep "/" (lib.take (n + 1) parts)) (lib.length parts);

  # deploy.sh curls this from master; pin it instead.
  zsh = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/rupa/z/v1.12/z.sh";
    sha256 = "0wpbkfwg53czjlwk3kr7sbvvxwmgksvv58yxxz4svlbxdfbwajx7";
  };

  # All my preferred vim plugins
  local-vimrc = pkgs.vimUtils.buildVimPlugin {
    pname = "local_vimrc";
    version = "2.2.9";
    src = pkgs.fetchFromGitHub {
      owner = "LucHermitte";
      repo = "local_vimrc";
      rev = "2.2.9";
      sha256 = "1vba2l8gzy0xmihr4g7z3rpjpfh8k740ah1jcmay41zninbmsppz";
    };
    dependencies = [ pkgs.vimPlugins.lh-vim-lib ];
  };
  vimPack = pkgs.vimUtils.packDir {
    dotfiles.start = with pkgs.vimPlugins; [
      lh-vim-lib
      local-vimrc
      vim-surround
      vim-repeat
      vimtex
      vim-autoformat
      julia-vim
      coc-nvim
      vim-fugitive
      vim-rhubarb
      vim-gitgutter
      vimspector
      markdown-preview-nvim
      coc-clangd
      coc-json
      coc-pyright
      coc-rust-analyzer
    ];
  };

  # Read-only symlinks into the Nix store, refreshed on every activation.
  links = {
    ".bash_aliases" = ./dotfiles/bash_aliases;
    ".bashrc" = ./dotfiles/bashrc;
    ".gitconfig" = ./dotfiles/gitconfig;
    ".inputrc" = ./dotfiles/inputrc;
    ".tmux.conf" = ./dotfiles/tmux.conf;
    ".vimrc" = ./dotfiles/vimrc;
    "${xdg.configHome}/foot" = ./dotfiles/foot;
    "${xdg.configHome}/git" = ./dotfiles/git;
    "${xdg.configHome}/gdb" = ./dotfiles/gdb;
    # Only config.yml: gh writes hosts.yml (see the tmpfiles rules below).
    # `gh config set` without -h fails on the read-only link; edit it here.
    "${xdg.configHome}/gh/config.yml" = ./dotfiles/gh/config.yml;
    "${xdg.configHome}/jj" = ./dotfiles/jj;
    "${xdg.configHome}/ripgrep.conf" = ./dotfiles/ripgrep.conf;
    "${xdg.configHome}/sway" = ./dotfiles/sway;
    "${xdg.configHome}/waybar" = ./dotfiles/waybar;
    ".vim/after" = ./dotfiles/vim/after;
    ".vim/pack" = "${vimPack}/pack";
    "bin/clean-empty-dirs.py" = ./dotfiles/bin/clean-empty-dirs.py;
    "bin/z.sh" = zsh;
  };
in
{
  imports = [ ./persistence.nix ];

  users.users.${user} = {
    isNormalUser = true;
    extraGroups = [
    "wheel"
    "docker"
    "networkmanager"
    "wireshark"
    ];
  };

  nixpkgs.config.allowUnfree = true;

  environment.systemPackages = with pkgs; [
    actionlint
    autoconf
    automake
    bat
    bubblewrap
    cargo-binutils
    cargo-deb
    cargo-outdated
    cargo-udeps
    (lib.lowPrio clang)
    clang-tools # clang-format, clangd
    claude-code
    cmake
    cowsay
    curl
    difftastic
    dotnet-sdk
    fd
    file
    fortune
    gcc
    gdb
    gh
    gimp
    graphviz
    helix
    hexedit
    imagemagick
    iperf3
    jdk21
    jq
    libreoffice
    libnotify # notify-send, for `alert` and `timer` in bash_aliases
    libtool
    llvm
    lz4
    mako # notification daemon, started by the sway config
    meson
    mergiraf
    mold
    moreutils
    musl.dev
    net-tools # ifconfig, for `ips` in bash_aliases
    ninja
    nodejs
    openvpn
    protobuf
    python3
    (lib.lowPrio python314)
    ripgrep
    ruff
    rustup
    sd
    shellcheck
    slurp
    sqlite
    swappy
    taplo
    texliveMedium
    tmux
    traceroute
    typst
    unzip
    valgrind
    vlc
    vim-full
    waybar
    wineWow64Packages.stable
    winetricks
    wireguard-tools
    yq
    zig
    zip
    zoom-us
    zstd
  ];

  fonts.packages = [ pkgs.dejavu_fonts ];

 # git-lfs, with its filters in the system gitconfig (`git lfs install` would
 # try to write to the read-only ~/.gitconfig)
 programs.git = {
   enable = true;
   package = pkgs.gitFull; # includes gitk
   lfs.enable = true;
 };

 # Wireshark with its GUI; members of the wireshark group can capture
 programs.wireshark = {
   enable = true;
   package = pkgs.wireshark;
 };

 # With the virtual camera, so OBS's output can be used as a webcam in Zoom
 programs.obs-studio = {
   enable = true;
   enableVirtualCamera = true;
 };

 networking.networkmanager.enable = true;
 services.tailscale.enable = true;

 time.timeZone = "America/Los_Angeles";

 # Audio (pactl in the sway config and waybar talk to pipewire-pulse)
 security.rtkit.enable = true;
 services.pipewire = {
   enable = true;
   alsa.enable = true;
   pulse.enable = true;
 };

 # Secret Service keyring, for gh, Chrome, Slack, VS Code, etc. The login PAM
 # stack (which greetd uses) unlocks it with the login password. Its keyrings
 # live in $XDG_DATA_HOME/keyrings, which is persisted.
 services.gnome.gnome-keyring.enable = true;
 # Its SSH agent (gcr-ssh-agent) is on by default with it; SSH_AUTH_SOCK is set
 # in environment.extraInit below.

 hardware.bluetooth.enable = true;
 services.printing.enable = true;
 services.fwupd.enable = true;

 # install_docker_engine
 virtualisation.docker.enable = true;

 # Keep rustup's toolchains and cargo's registry with other persisted data
 #
 # TODO Migrate to proper XDG configuration once supported.
 environment.sessionVariables = {
   RUSTUP_HOME = "$HOME/${xdg.dataHome}/rustup";
   CARGO_HOME = "$HOME/${xdg.dataHome}/cargo";
   # Wine's prefix (default ~/.wine)
   WINEPREFIX = "$HOME/${xdg.dataHome}/wine";
 };
 environment.extraInit = ''
   # For anything installed with `cargo install`
   export PATH="$PATH:$CARGO_HOME/bin"

   # The keyring's SSH agent. Its unit only exports SSH_AUTH_SOCK to systemd's
   # environment, which sway (started by greetd) doesn't inherit. Left alone
   # when already set, e.g. by agent forwarding.
   if [ -z "$SSH_AUTH_SOCK" ] && [ -n "$XDG_RUNTIME_DIR" ]; then
     export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/gcr/ssh"
   fi
 '';

 programs.sway.enable = true;

 # Boot to a login prompt that starts sway after logging in
 services.greetd = {
   enable = true;
   settings.default_session.command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --cmd sway";
 };

 # Autostarted by the sway config
 programs.firefox.enable = true;
 programs.thunderbird.enable = true;

 # Point programs that follow the XDG base directory spec at the same paths the
 # dotfiles are linked into and persistence.nix persists.
 environment.sessionVariables = {
   XDG_CONFIG_HOME = "$HOME/${xdg.configHome}";
   XDG_DATA_HOME = "$HOME/${xdg.dataHome}";
   XDG_STATE_HOME = "$HOME/${xdg.stateHome}";
   XDG_CACHE_HOME = "$HOME/${xdg.cacheHome}";
   # gdb doesn't follow the spec on its own
   GDBHISTFILE = "$HOME/${xdg.stateHome}/gdb/history";
   # Claude Code doesn't either; this moves ~/.claude and ~/.claude.json
   # (settings, credentials, history) here
   CLAUDE_CONFIG_DIR = "$HOME/${xdg.configHome}/claude";
 };

 systemd.tmpfiles.rules =
   # Create directories as the user (tmpfiles would otherwise create them as root)
   map (dir: "d ${home}/${dir} 0755 ${user} ${group} -") (
     lib.unique (
       lib.concatMap ancestorsAndSelf [
         xdg.configHome
         xdg.dataHome
         xdg.stateHome
         # Not xdg.cacheHome: persistence.nix has its own rule for it
         "${xdg.stateHome}/gdb" # gdb won't create its history file's directory
         "${xdg.configHome}/gh"
         "${xdg.stateHome}/gh"
         ".vim"
         "bin"
       ]
     )
   )
   ++ lib.mapAttrsToList (path: src: "L+ ${home}/${path} - - - - ${src}") links
   ++ [
     # tmux.conf sources this; create it empty so tmux doesn't warn
     "f ${home}/${xdg.configHome}/tmux.local.conf 0644 ${user} ${group} -"
     # gh's logins (the tokens themselves are in the keyring), kept in
     # persisted state; gh writes through the link. Seeded on first boot: if
     # hosts.yml is empty, gh's first write also rewrites config.yml, which
     # fails on the read-only link.
     "f ${home}/${xdg.stateHome}/gh/hosts.yml 0600 ${user} ${group} - github.com: {}"
     "L+ ${home}/${xdg.configHome}/gh/hosts.yml - - - - ${home}/${xdg.stateHome}/gh/hosts.yml"
   ];

 hardware.enableRedistributableFirmware = true;

 # flake.nix pins nixpkgs; nixosSystem also points the registry and NIX_PATH
 # (`nix shell nixpkgs#...`, `nix-shell -p`) at that same pinned nixpkgs.
 nix.settings.experimental-features = [ "nix-command" "flakes" ];

 system.stateVersion = "26.11";
}
