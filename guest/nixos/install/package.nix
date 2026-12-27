{ lib, stdenvNoCC, python3, makeWrapper, nix }:

stdenvNoCC.mkDerivation {
  pname = "try-nixos-install";
  version = "1";

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    install -Dm0755 ${./install.py} "$out/lib/try-nixos-install/install.py"

    makeWrapper ${python3}/bin/python3 "$out/bin/try-nixos-install" \
      --add-flags "$out/lib/try-nixos-install/install.py" \
      --set PYTHONDONTWRITEBYTECODE 1 \
      --set TRY_NIXOS_INSTALL_NIX_BIN ${lib.escapeShellArg "${nix}/bin/nix"}

    runHook postInstall
  '';
}
