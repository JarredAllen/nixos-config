# Configuration for my PS dev laptop
{ config, pkgs, lib, ... }:

{
  imports = [
    ./base.nix
    # Generated on the laptop with `nixos-generate-config --no-filesystems`, so
    # it only has kernel modules and microcode; the disks are declared below.
    # `git add` it after generating: flakes ignore untracked files.
    ./hardware-configuration.nix
  ];

  # Matches the flake output, so `nixos-rebuild switch --flake .` picks it
  networking.hostName = "ps-dev";

  # Full-disk encryption: LVM on LUKS, so /persist and swap unlock with one
  # passphrase. Only the ESP is unencrypted. Partitioning (see the partlabels):
  #   ESP        1G vfat, partlabel ESP
  #   cryptroot  rest, partlabel cryptroot: LUKS2 -> LVM VG "vg" -> LVs "swap", "persist"
  # Install with /persist mounted at /mnt/persist, /mnt/persist/nix bind-mounted
  # at /mnt/nix, and the ESP at /mnt/boot.
  boot.initrd.luks.devices.cryptroot = {
    device = "/dev/disk/by-partlabel/cryptroot";
    # TRIM for the SSD. Reveals which blocks are in use, but not their contents.
    allowDiscards = true;
  };

  # / is a tmpfs (see persistence.nix)
  fileSystems."/persist" = {
    device = "/dev/vg/persist";
    fsType = "ext4";
  };
  fileSystems."/boot" = {
    device = "/dev/disk/by-partlabel/ESP";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  # Encrypted along with /persist, and big enough to hibernate into (the sway
  # config binds `systemctl hibernate`)
  swapDevices = [ { device = "/dev/vg/swap"; } ];
  boot.resumeDevice = "/dev/vg/swap";

  # /etc is reset every boot, so `passwd` can't stick; the hash lives on disk
  # instead (`mkpasswd > /persist/passwords/jarred`).
  users.mutableUsers = false;
  users.users.jarred = {
    initialPassword = lib.mkForce null;
    hashedPasswordFile = "/persist/passwords/jarred";
  };

  persistence.home = [ ".aws" ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  environment.systemPackages = with pkgs; [
    alsa-utils
    awscli2
    corepack_24
    diesel-cli
    docker-compose
    gccmakedep
    gnumake
    gnupg
    imake
    makedepend
    nodejs_24
    pkg-config
    playerctl
    slack
    uv
    wget
    xvfb-run
  ];
}
