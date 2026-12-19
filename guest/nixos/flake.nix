{
  description = "Try Nixos guest system and factory disk image";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/d33083e70a19ddc785e800fe616d5458c4651efb";

  outputs = { self, nixpkgs }:
    let
      system = "aarch64-linux";
      nixos = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [ ./configuration.nix ];
      };
      pkgs = nixos.pkgs;
      diskImage = import "${nixpkgs}/nixos/lib/make-disk-image.nix" {
        pkgs = pkgs;
        lib = nixpkgs.lib;
        config = nixos.config;
        name = "try-nixos-image";
        baseName = "try-nixos-aarch64";
        format = "raw";
        partitionTableType = "efi";
        bootSize = "1G";
        diskSize = 20480;
        label = "nixos";
        installBootLoader = true;
        deterministic = true;
        copyChannel = false;
        touchEFIVars = false;
      };
      tools = pkgs.symlinkJoin {
        name = "try-nixos-build-tools";
        paths = with pkgs; [
          bash
          coreutils
          findutils
          gawk
          gnugrep
          gnused
          jq
          zstd
        ];
      };
    in {
      nixosConfigurations.try-nixos = nixos;
      packages.${system} = {
        disk-image = diskImage;
        tools = tools;
        default = diskImage;
      };
    };
}
