{
  lib,
  stdenvNoCC,
  fetchzip,
}:

let
  # Version, asset URL and hash live in ../nix-upkeep/lock.json, managed
  # by nix-upkeep via ../nix-upkeep/config.toml.
  sources = (lib.importJSON ../nix-upkeep/lock.json).packages.cica-font;

  inherit (sources) version;
in
stdenvNoCC.mkDerivation {
  pname = "cica";
  inherit version;

  src = fetchzip (sources.assets.src // { stripRoot = false; });

  installPhase = ''
    runHook preInstall

    install -Dm644 *.ttf -t $out/share/fonts/truetype/cica

    runHook postInstall
  '';

  meta = with lib; {
    description = "Cica font - Japanese programming font with Nerd Fonts";
    homepage = "https://github.com/miiton/Cica";
    license = licenses.ofl;
    platforms = platforms.all;
  };
}
