{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  # Version, asset names and hashes live in ./sources.json, the single
  # source shared with cica-font and scripts/update-pkg.sh. mise is
  # taken from the official GitHub release binaries because nixpkgs
  # reflects new releases only after its staging cycle and often has
  # no cached build yet. The Linux assets are the static musl builds,
  # which run on NixOS as-is.
  sources = (lib.importJSON ./sources.json).mise;

  inherit (sources) version;

  tag = "${sources.tagPrefix}${version}";

  asset =
    sources.assets.${stdenvNoCC.hostPlatform.system}
      or (throw "mise: no official binary for ${stdenvNoCC.hostPlatform.system}");

  url =
    lib.replaceStrings
      [ "{repo}" "{tag}" "{version}" "{name}" ]
      [
        sources.repo
        tag
        version
        asset.name
      ]
      sources.urlTemplate;
in
stdenvNoCC.mkDerivation {
  pname = "mise";
  inherit version;

  src = fetchurl {
    inherit url;
    hash = asset.hash;
  };

  sourceRoot = "mise";

  installPhase = ''
    runHook preInstall

    install -Dm755 bin/mise $out/bin/mise
    install -Dm644 man/man1/mise.1 $out/share/man/man1/mise.1

    runHook postInstall
  '';

  meta = {
    description = "The front-end to your dev environment";
    homepage = "https://mise.jdx.dev";
    license = lib.licenses.mit;
    mainProgram = "mise";
    platforms = builtins.attrNames sources.assets;
  };
}
