# Source: https://github.com/NixOS/nixpkgs/blob/08188e72276848880a783b2a36619fe3766f3173/pkgs/by-name/de/deepseek-harness/package.nix
# Ref: nixos-unstable (commit 08188e72276848880a783b2a36619fe3766f3173)
# License: MIT (NixOS/nixpkgs) (see ./COPYING.nixpkgs)

{
  lib,
  stdenv,
  autoPatchelfHook,
  bubblewrap,
  curl,
  fetchFromGitHub,
  fetchPnpmDeps,
  makeBinaryWrapper,
  nodejs_24,
  pnpm_11,
  pnpmBuildHook,
  pnpmConfigHook,
  runCommand,
  testers,
}:

let
  sources = (lib.importJSON ../../nix-upkeep/lock.json).packages.deepseek-harness;
  inherit (sources) version;
  ownerRepo = lib.splitString "/" sources.repo;
  runtimePath = lib.makeBinPath (
    [ pnpm_11 ] ++ lib.optionals stdenv.hostPlatform.isLinux [ bubblewrap ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "deepseek-harness";
  inherit version;

  strictDeps = true;
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = lib.elemAt ownerRepo 0;
    repo = lib.elemAt ownerRepo 1;
    rev = sources.rev;
    hash = sources.assets.src.hash;
  };

  # internalModules() calls node-addon-require-builtin unconditionally, but
  # its binary scan does not recognize toolchain-built Node
  # (Unsupported/no-getter), breaking every `dsh --profile …` boot. Prefer a
  # plain require under --expose-internals (which the wrapper below passes).
  patches = [
    ./expose-internals-profile-resolution.patch
  ];

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = sources.assets.pnpmDeps.hash;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    nodejs_24
    pnpmConfigHook
    pnpmBuildHook
    pnpm_11
    makeBinaryWrapper
  ];

  buildInputs = [
    stdenv.cc.cc.lib
  ];

  dontAutoPatchelf = true;

  preBuild = ''
    autoPatchelf node_modules/.pnpm/@tsrs+* || true
    export DSH_CLIENT_COMMIT_HASH="${sources.rev}"
    export DSH_CLIENT_BUILD_PROFILE="official";
  '';

  # The root 'build' script runs both 'build:lib' and 'build:web'
  # pnpmBuildHook runs 'pnpm run build' by default
  installPhase = ''
    runHook preInstall

    mkdir -p $out/libexec/dsh
    cp -r . $out/libexec/dsh/

    # Drop dangling symlinks from optional cross-platform packages.
    find $out/libexec/dsh/node_modules/.pnpm -type l ! -exec test -e {} \; -delete

    # Mirror workspace packages to the root node_modules so the loader's bare import() resolves.
    shopt -s nullglob
    store_scopes=("$out/libexec/dsh/node_modules/.pnpm/node_modules/"@*/)
    for scope in "''${store_scopes[@]}"; do
      scope_name=$(basename "$scope")
      mkdir -p "$out/libexec/dsh/node_modules/$scope_name"
      for pkg in "$scope"*; do
        # -n: do not dereference an existing symlink-to-dir
        ln -sfn "../.pnpm/node_modules/$scope_name/$(basename "$pkg")" \
          "$out/libexec/dsh/node_modules/$scope_name/$(basename "$pkg")"
      done
    done

    # --expose-internals is required by the HMR service and the loader's internal module loader
    makeBinaryWrapper ${nodejs_24}/bin/node $out/bin/dsh \
      --prefix PATH : ${runtimePath} \
      --add-flags "--expose-internals $out/libexec/dsh/apps/cli/lib/bin.js"

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    export HOME=$TMPDIR
    $out/bin/dsh --version
  '';

  passthru = {
    inherit (finalAttrs) pnpmDeps;
    tests = {
      version = testers.testVersion { package = finalAttrs.finalPackage; };
      web-boot =
        runCommand "deepseek-harness-web-boot"
          {
            nativeBuildInputs = [
              curl
              finalAttrs.finalPackage
            ];
          }
          ''
            export HOME=$TMPDIR
            dsh --profile web --no-open --port 0 >server.log 2>&1 &
            pid=$!
            trap 'kill $pid 2>/dev/null || true' EXIT
            for i in $(seq 1 30); do
              if launch_url=$(grep -o 'http://127.0.0.1:[0-9]\+/?token=[^[:space:]]*' server.log); then
                break
              fi
              sleep 1
            done
            if [ -z "''${launch_url:-}" ]; then
              echo "dsh web profile failed to print the authenticated launch URL" >&2
              cat server.log >&2
              exit 1
            fi
            echo "✓ Found launch URL on server logs ($launch_url)"
            curl --fail --silent --show-error --location -c cookies.txt "$launch_url" | grep -q '<!doctype html>'
            touch $out
          '';
    };
  };

  meta = {
    description = "AI agent harness with a plugin-based architecture";
    longDescription = ''
      DeepSeek Harness (dsh) is a self-hosted AI agent harness built around a
      plugin architecture — "Everything is a Plugin". It ships a CLI and a web
      UI and is extended through workspace plugins.
    '';
    homepage = "https://github.com/deepseek-ai/deepseek-harness";
    license = lib.licenses.mit;
    mainProgram = "dsh";
    platforms = [
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
