{ lib, stdenvNoCC, python3, makeWrapper, foot, quickshell, hyprland }:

stdenvNoCC.mkDerivation {
  pname = "try-nixos-desktop";
  version = "1";

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    resource_dir="$out/lib/try-nixos-desktop"
    mkdir -p "$resource_dir/agent" "$resource_dir/hyprland" "$out/bin"
    install -m 0644 ${./cli.py} "$resource_dir/agent/cli.py"
    install -m 0644 ${./config.py} "$resource_dir/agent/config.py"
    install -m 0644 ${./defaults.json} "$resource_dir/agent/defaults.json"
    install -m 0644 ${./AGENTS.md} "$resource_dir/agent/AGENTS.md"
    install -m 0644 ${../hyprland/hyprland.lua} "$resource_dir/hyprland/hyprland.lua"

    makeWrapper ${python3}/bin/python3 "$out/bin/try-nixos-desktop" \
      --add-flags "$resource_dir/agent/cli.py" \
      --set PYTHONDONTWRITEBYTECODE 1 \
      --set TRY_NIXOS_DESKTOP_FOOT_BIN ${lib.escapeShellArg "${foot}/bin/foot"} \
      --set TRY_NIXOS_DESKTOP_QUICKSHELL_BIN ${lib.escapeShellArg "${quickshell}/bin/quickshell"} \
      --set TRY_NIXOS_DESKTOP_HYPRCTL_BIN ${lib.escapeShellArg "${hyprland}/bin/hyprctl"}

    runHook postInstall
  '';
}
