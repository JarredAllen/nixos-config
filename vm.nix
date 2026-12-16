# Configuration for standing up a VM.
{ config, pkgs, ... }:

{
  imports = [ ./base.nix ];

  nixpkgs.hostPlatform = "x86_64-linux";

  # Ensure enough disk and memory if running in a VM
  virtualisation.vmVariant.virtualisation = {
    diskSize = 64 * 1024; # MiB
    memorySize = 8 * 1024; # MiB
    cores = 8;
  };

  users.users.jarred.initialPassword = "test";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
}
