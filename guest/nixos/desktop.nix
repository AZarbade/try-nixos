{ config, lib, pkgs, ... }:

let
  desktopCli = pkgs.callPackage ./desktop/agent/package.nix {
    foot = pkgs.foot;
    quickshell = pkgs.quickshell;
    hyprland = pkgs.hyprland;
  };

  quickshellConfig = pkgs.runCommand "try-nixos-quickshell-config" { } ''
    mkdir -p $out
    cp ${./desktop/quickshell/shell.qml} $out/shell.qml
    cp ${./desktop/agent/defaults.json} $out/defaults.json
  '';

  hyprlandSession = pkgs.writeShellScript "try-nixos-hyprland-session" ''
    set -eu
    profile="''${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles/profile"
    mkdir -p "$HOME/.local/share/applications"
    export PATH="$profile/bin:$PATH"
    export XDG_DATA_DIRS="$profile/share:$HOME/.local/share:''${XDG_DATA_DIRS:-/run/current-system/sw/share:/usr/share}"
    config_path="$(${desktopCli}/bin/try-nixos-desktop render-hyprland 2>/dev/null)"
    if [ ! -f "$config_path" ]; then
      echo "try-nixos-desktop: could not render the Hyprland configuration" >&2
      exit 1
    fi
    exec /run/current-system/sw/bin/Hyprland -c "$config_path"
  '';

  sessionCommand = "${lib.getExe pkgs.uwsm} start -e -D Hyprland -F -- ${hyprlandSession}";

  greeterCommand = lib.escapeShellArgs [
    (lib.getExe pkgs.tuigreet)
    "--time"
    "--greeting"
    "Try NixOS"
    "--cmd"
    sessionCommand
  ];

  seedGuide = pkgs.writeShellScript "try-nixos-desktop-guide" ''
    set -eu
    group="$(id -gn nixos)"
    install -d -o nixos -g "$group" -m 0755 /home/nixos
    guide="$(mktemp)"
    ${desktopCli}/bin/try-nixos-desktop instructions > "$guide"
    install -o nixos -g "$group" -m 0644 "$guide" /home/nixos/AGENTS.md
    rm -f "$guide"
  '';
in
{
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  programs.foot = {
    enable = true;
    settings.main.font = "JetBrainsMono Nerd Font:size=11";
  };

  programs.neovim = {
    enable = true;
    defaultEditor = true;
  };

  hardware.graphics.enable = true;

  networking.networkmanager.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  services.upower.enable = true;
  security.polkit.enable = true;

  fonts.packages = with pkgs; [
    dejavu_fonts
    nerd-fonts.jetbrains-mono
  ];

  environment.systemPackages = with pkgs; [
    adwaita-icon-theme
    desktopCli
    firefox
    networkmanager
    quickshell
    wireplumber
  ];

  environment.etc."xdg/quickshell/try-nixos".source = quickshellConfig;

  systemd.services.try-nixos-desktop-guide = {
    description = "Seed the Try NixOS desktop agent guide";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    unitConfig.ConditionPathExists = "!/home/nixos/AGENTS.md";
    path = [ pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${seedGuide}";
    };
  };

  services.greetd = {
    enable = true;
    useTextGreeter = true;
    settings = {
      terminal.vt = 1;
      initial_session = {
        command = sessionCommand;
        user = "nixos";
      };
      default_session = {
        command = greeterCommand;
        user = "greeter";
      };
    };
  };
}
