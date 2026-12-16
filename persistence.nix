# Make disk reset to its configured state on every boot: / is a tmpfs, and
# only the paths below survive, bind-mounted from the disk at /persist. Each
# machine sets fileSystems."/persist"'s device (the VM uses its own disk).
{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.persistence;
  user = "jarred";
  group = config.users.users.${user}.group;
  # Not config.users.users.${user}.home: fileSystems can't depend on users
  # (infinite recursion)
  home = "/home/${user}";
  xdg = import ./xdg.nix;

  # Programs that don't follow XDG_CONFIG_HOME get their preferred path linked into XDG_DATA_HOME.
  dataLinks = {
    "${xdg.configHome}/mozilla" = "mozilla"; # Firefox
    "${xdg.configHome}/thunderbird" = "thunderbird";
    # Not "claude": the native installer keeps its binaries in
    # $XDG_DATA_HOME/claude, and uninstalling it deletes that directory
    "${xdg.configHome}/claude" = "claude-code"; # Claude Code's CLAUDE_CONFIG_DIR
    "${xdg.configHome}/Slack" = "Slack"; # caches split out by dataCaches
    "${xdg.configHome}/GIMP" = "GIMP";
    "${xdg.configHome}/obs-studio" = "obs-studio"; # scenes, profiles, logs
    "${xdg.configHome}/libreoffice" = "libreoffice"; # user profile
    "${xdg.configHome}/vlc" = "vlc-config"; # Not "vlc": VLC uses $XDG_DATA_HOME/vlc itself
    # Menus that Wine adds for programs installed in it
    "${xdg.configHome}/menus" = "menus";
    ".zoom" = "zoom"; # Zoom's login, chats and downloads
    "${xdg.configHome}/Logic" = "Logic"; # Saleae Logic 2; caches split out by dataCaches
  };

  # Single files, for programs that keep a file directly in ~/.config. Only for
  # programs that write through the link (Qt's QSettings does) rather than
  # replacing it.
  dataFileLinks = {
    "${xdg.configHome}/zoomus.conf" = "zoom-config/zoomus.conf";
    "${xdg.configHome}/zoom.conf" = "zoom-config/zoom.conf";
  };

  # Caches inside a dataLinks directory, linked out to the (unpersisted) cache
  # directory, for programs like Electron apps that keep caches with their
  # data. If a program replaces a link with a real directory, that cache just
  # persists until the next boot restores the link.
  dataCaches = {
    Slack = [
      "Cache"
      "Code Cache"
      "DawnGraphiteCache"
      "DawnWebGPUCache"
      "GPUCache"
      "GPUPersistentCache"
      "Service Worker/CacheStorage"
    ];
    Logic = [
      "Cache"
      "Code Cache"
      "DawnCache"
      "GPUCache"
    ];
  };

  # "a/b/c" -> [ "a" "a/b" ], the directories above a path
  ancestors =
    path:
    let
      parts = lib.splitString "/" path;
    in
    lib.genList (n: lib.concatStringsSep "/" (lib.take (n + 1) parts)) (lib.length parts - 1);

  tmpfsRoot = {
    device = "tmpfs";
    fsType = "tmpfs";
    options = [ "mode=755" ];
  };
  binds = lib.genAttrs (map (path: "${home}/${path}") cfg.home ++ cfg.system) (target: {
    device = "/persist${target}";
    fsType = "none";
    options = [ "bind" ];
  });
in
{
  options.persistence = {
    home = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = "Paths in the user's home that survive reboots.";
    };
    system = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = "System directories that survive reboots.";
    };
  };

  config = {
    # Programs following the XDG base directory spec keep their data and state
    # here. Config is not persisted: it comes from the NixOS configuration.
    persistence.home = [
      "Documents"
      "Music"
      "Pictures"
      "Videos"
      ".ssh"
      ".gnupg"
      xdg.dataHome
      xdg.stateHome
      # On disk only to keep it out of RAM (/ is a tmpfs); emptied every boot
      # by the tmpfiles rule below.
      xdg.cacheHome
    ];
    persistence.system = [
      # Without these (and machine-id), `journalctl -b -1` has nothing to show
      "/var/log/journal"
      # Timer stamps, the random seed, backlight levels
      "/var/lib/systemd"
    ]
    ++ lib.optional config.virtualisation.docker.enable "/var/lib/docker"
    ++ lib.optional config.networking.networkmanager.enable "/etc/NetworkManager/system-connections"
    ++ lib.optional config.hardware.bluetooth.enable "/var/lib/bluetooth"
    # Node key and login, so the machine doesn't re-register every boot
    ++ lib.optional config.services.tailscale.enable "/var/lib/tailscale"
    # Configured printers
    ++ lib.optional config.services.printing.enable "/var/lib/cups";

    fileSystems = {
      "/" = tmpfsRoot;
      "/persist".neededForBoot = true;
      # The installer puts the store here (see ps-dev.nix)
      "/nix" = {
        device = "/persist/nix";
        fsType = "none";
        options = [ "bind" ];
      };
    }
    // binds;

    # The VM ignores fileSystems above, and uses its own disk and the host's
    # store instead.
    virtualisation.vmVariant =
      { config, ... }:
      {
        virtualisation.fileSystems = {
          "/" = lib.mkForce tmpfsRoot;
          "/persist" = {
            device = config.virtualisation.rootDevice;
            fsType = "ext4";
            neededForBoot = true;
          };
        }
        // binds;
      };

    # Keeps users' and groups' IDs stable across reboots. Linked rather than
    # bind-mounted: a bind mount here would be needed in stage 1, which fails
    # if /persist doesn't have it yet (e.g. a fresh VM disk).
    system.activationScripts.persistNixos = ''
      install -d /persist/var/lib/nixos
      if [ ! -L /var/lib/nixos ]; then
        if [ -d /var/lib/nixos ]; then
          cp -an /var/lib/nixos/. /persist/var/lib/nixos/
          rm -rf /var/lib/nixos
        fi
        mkdir -p /var/lib
        ln -s /persist/var/lib/nixos /var/lib/nixos
      fi
    '';
    system.activationScripts.users.deps = [ "persistNixos" ];

    # Generated on first boot, then kept so the journal and anything else keyed
    # on it carry over
    environment.etc.machine-id.source = "/persist/etc/machine-id";
    system.activationScripts.persistMachineId = ''
      install -d /persist/etc
      if [ ! -s /persist/etc/machine-id ]; then
        ${pkgs.systemd}/bin/systemd-id128 new > /persist/etc/machine-id
      fi
    '';
    system.activationScripts.etc.deps = [ "persistMachineId" ];

    # Create the bind mount sources, and the mount points' parents as the
    # user, before systemd mounts them (it would otherwise create them as root).
    system.activationScripts.persistence = {
      deps = [ "users" ];
      text =
        lib.concatMapStrings
          (dir: ''
            install -d -o ${user} -g ${group} ${dir}
          '')
          (map (path: "${home}/${path}") (lib.unique (lib.concatMap ancestors cfg.home)))
        # 0700 for ~/.ssh and ~/.gnupg, which complain otherwise
        + lib.concatMapStrings (dir: ''
          install -d -m 0700 -o ${user} -g ${group} ${dir}
        '') (map (path: "/persist${home}/${path}") cfg.home)
        + lib.concatMapStrings (dir: ''
          install -d /persist${dir} ${dir}
        '') cfg.system;
    };

    systemd.tmpfiles.rules =
      # Empty the cache at boot. `!` limits this to boot: `nixos-rebuild
      # switch` also runs `systemd-tmpfiles --remove`, and would otherwise
      # empty it under running programs. Other rules then recreate what they
      # need in it (tmpfiles removes before it creates).
      [ "D! ${home}/${xdg.cacheHome} 0700 ${user} ${group} -" ]
      ++ lib.concatLists (
        lib.mapAttrsToList (path: dir: [
          "d ${home}/${xdg.dataHome}/${dir} 0700 ${user} ${group} -"
          "L+ ${home}/${path} - - - - ${home}/${xdg.dataHome}/${dir}"
        ]) dataLinks
      )
      ++ lib.unique (
        lib.concatLists (
          lib.mapAttrsToList (path: file: [
            "d ${home}/${xdg.dataHome}/${dirOf file} 0700 ${user} ${group} -"
            "f ${home}/${xdg.dataHome}/${file} 0600 ${user} ${group} -"
            "L+ ${home}/${path} - - - - ${home}/${xdg.dataHome}/${file}"
          ]) dataFileLinks
        )
      )
      # Paths are quoted, and spaces escaped in link targets, since cache names
      # like "Code Cache" have them.
      ++ lib.unique (
        lib.concatLists (
          lib.mapAttrsToList (
            dir: caches:
            let
              data = "${home}/${xdg.dataHome}/${dir}";
              cache = "${home}/${xdg.cacheHome}/${dir}";
              dirRule = path: ''d "${path}" 0700 ${user} ${group} -'';
            in
            [ (dirRule cache) ]
            ++ lib.concatMap (
              sub:
              # Created as the user, since tmpfiles would create them as root
              map (a: dirRule "${data}/${a}") (ancestors sub)
              ++ map (a: dirRule "${cache}/${a}") (ancestors sub ++ [ sub ])
              ++ [
                ''L+ "${data}/${sub}" - - - - ${lib.replaceStrings [ " " ] [ "\\x20" ] "${cache}/${sub}"}''
              ]
            ) caches
          ) dataCaches
        )
      );
  };
}
