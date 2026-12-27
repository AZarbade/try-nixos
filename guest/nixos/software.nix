{ pkgs, ... }:

let
  installer = pkgs.callPackage ./install/package.nix { };
in
{
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  nix.registry.nixpkgs.to = {
    type = "github";
    owner = "NixOS";
    repo = "nixpkgs";
    ref = "nixos-26.11";
  };

  environment.systemPackages = [
    installer
    pkgs.nix
  ];
}
