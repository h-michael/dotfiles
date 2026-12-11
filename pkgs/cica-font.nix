{
  lib,
  stdenvNoCC,
  fetchzip,
}:

let
  # Version and hash live in ./sources.json, the single source shared
  # with mise and scripts/update-pkg.sh.
  sources = (lib.importJSON ./sources.json).cica-font;

  inherit (sources) version;

  tag = "${sources.tagPrefix}${version}";

  url =
    lib.replaceStrings
      [ "{repo}" "{tag}" "{version}" ]
      [
        sources.repo
        tag
        version
      ]
      sources.urlTemplate;
in
stdenvNoCC.mkDerivation {
  pname = "cica";
  inherit version;

  src = fetchzip {
    inherit url;
    hash = sources.assets.src.hash;
    stripRoot = false;
  };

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
