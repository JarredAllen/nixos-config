{
  description = "My NixOS systems";

  # To move to a new release, change the branch here and run `nix flake update`.
  # (Leave system.stateVersion in base.nix alone once a machine is installed.)
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
    let
      system = modules: nixpkgs.lib.nixosSystem { inherit modules; };
    in
    {
      # sudo nixos-rebuild switch --flake .#ps-dev
      nixosConfigurations.ps-dev = system [ ./ps-dev.nix ];
      # nixos-rebuild build-vm --flake .#vm
      nixosConfigurations.vm = system [ ./vm.nix ];
    };
}
