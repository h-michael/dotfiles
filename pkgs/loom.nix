# AMD Loom (ROCm/hrx-system) serving tools: loom-serve, amdf-info and
# loom-fetch, built from a pinned upstream main revision. Loom drives AMD
# GPUs and NPUs through its own driver (libamdf) and x86 CPUs through the
# IREE task driver: no ROCm runtime or device toolchain is involved, and
# no HIP library is installed.
#
# The revision is a main commit whose cmake_postsubmit workflow passed.
# scripts/update-pkg.sh advances the pin to the newest commit with that
# property, refreshes the source, deps and pnpmDeps hashes, and keeps
# the update only when this package still builds.
{
  lib,
  fetchFromGitHub,
  stdenvNoCC,
  clangStdenv,
  cacert,
  cmake,
  curl,
  git,
  ninja,
  python3,
  fetchPnpmDeps,
  pnpmConfigHook,
  pnpm_10,
  nodejs,
  # Configure only and install the ninja target list, to check flags and
  # target paths after a revision bump without a full build.
  probeOnly ? false,
}:

let
  # Version, revision and hashes live in ./sources.json, the single
  # source shared with the other custom packages and
  # scripts/update-pkg.sh.
  sources = (lib.importJSON ./sources.json).loom;
  inherit (sources) version;
  revision = sources.rev;
  ownerRepo = lib.splitString "/" sources.repo;

  src = fetchFromGitHub {
    owner = lib.elemAt ownerRepo 0;
    repo = lib.elemAt ownerRepo 1;
    rev = revision;
    hash = sources.assets.src.hash;
  };

  # Every download pinned in MODULE.cmake.lock and Loom's ISA XML descriptor,
  # fetched once so the configure step can run without network access.
  deps = stdenvNoCC.mkDerivation {
    pname = "loom-deps";
    inherit version src;
    nativeBuildInputs = [
      cacert
      curl
      python3
    ];
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      python3 ${./hrx-deps.py} fetch . $out
      runHook postBuild
    '';
    dontInstall = true;
    dontFixup = true;
    outputHashMode = "recursive";
    outputHashAlgo = "sha256";
    outputHash = sources.assets.deps.hash;
  };

  # loom-serve embeds its dashboard, bundled at build time by Node tools
  # pinned in build_tools/serve_web/pnpm-lock.yaml. CMake would run
  # `pnpm install` itself; the locked store is fetched here instead and
  # installed offline into the staged tools directory after configure.
  pnpmDeps = fetchPnpmDeps {
    pname = "loom-serve-ui";
    inherit version src;
    sourceRoot = "${src.name}/build_tools/serve_web";
    pnpm = pnpm_10;
    fetcherVersion = 3;
    hash = sources.assets.pnpmDeps.hash;
  };

  # loom-fetch is pure Python; Hugging Face repositories go through
  # huggingface_hub (>=2.2,<3), everything else is the standard library.
  fetchPython = python3.withPackages (ps: [ ps.huggingface-hub ]);

  # Where CMake stages the dashboard build tools, relative to the build
  # directory the configure phase ends in.
  dashboardTools = "build_tools/serve_web/tools";

  tools = {
    "loom-serve" = "loom/src/loom/tools/loom-serve/loom-serve";
    "amdf-info" = "libamdf/tool/amdf-info/amdf-info";
  };
in
clangStdenv.mkDerivation {
  pname = "loom";
  inherit version src;

  postPatch = ''
    python3 ${./hrx-deps.py} rewrite . ${deps}
  '';

  nativeBuildInputs = [
    cmake
    ninja
    git
    python3
    pnpmConfigHook
    pnpm_10
    nodejs
  ];

  inherit pnpmDeps;
  pnpmRoot = dashboardTools;

  # pnpmConfigHook has installed the locked tools offline; mark CMake's
  # own install step done so ninja does not run it again without network.
  preBuild = ''
    touch ${dashboardTools}/node_modules/.loom-installed
  '';

  cmakeFlags = [
    "-DCMAKE_BUILD_TYPE=Release"
    "-DIREE_BUILD_TESTS=OFF"
    "-DIREE_BUILD_BENCHMARKS=OFF"
    "-DIREE_ENABLE_WERROR_FLAG=OFF"
    # libhrx is the HIP runtime; the serving tools do not need it.
    "-DLIBHRX_BUILD=OFF"
    # AMD GPU and XDNA NPU targets, with their libamdf HAL drivers.
    "-DLOOM_TARGET_ALL_AMD=ON"
    # x86 CPU target, so the task HAL driver (--device=task) can
    # compile and run the same source-defined models.
    "-DLOOM_TARGET_ALL_CPU=ON"
    # Packages may ship C++ program sources (input format 'cxx').
    "-DLOOM_IMPORT_CXX=ON"
    # Stamp the build identity loom-serve reports for --version; an
    # unstamped build says "development (commit unknown)".
    "-DCMAKE_CXX_FLAGS=-DBUILD_EMBED_LABEL=\\\"${version}@${revision}\\\""
  ];

  ninjaFlags = lib.attrValues tools;

  dontBuild = probeOnly;

  installPhase =
    if probeOnly then
      ''
        runHook preInstall
        mkdir -p $out
        ninja -t targets all > $out/targets.txt
        cp CMakeCache.txt $out/
        runHook postInstall
      ''
    else
      ''
        runHook preInstall
        ${lib.concatStringsSep "\n" (
          lib.mapAttrsToList (name: path: "install -Dm755 ${path} $out/bin/${name}") tools
        )}
        install -Dm644 $src/LICENSE $out/share/licenses/loom/LICENSE
        # loom-fetch: the model acquisition tool, run from the source tree's
        # Python package. It has no SDK catalog association in a source
        # build, so a catalog or repository must be named explicitly.
        mkdir -p $out/share/loom
        cp -r $src/loom/py $out/share/loom/py
        cat > $out/bin/loom-fetch <<EOF
        #!${fetchPython}/bin/python3
        import sys
        sys.path.insert(0, "$out/share/loom/py")
        from loom.model.fetch_main import main
        sys.exit(main())
        EOF
        chmod +x $out/bin/loom-fetch
        runHook postInstall
      '';

  # The tools start, without touching a GPU or NPU: --version and
  # --help query no hardware. loom-fetch imports its Hugging Face
  # dependencies lazily, inside functions, so --help resolves none of
  # them; constructing the client runs those imports and the
  # huggingface_hub version check, with no network or disk access.
  doInstallCheck = !probeOnly;
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/loom-serve --version
    $out/bin/amdf-info --help > /dev/null
    $out/bin/loom-fetch --help > /dev/null
    PYTHONPATH=$out/share/loom/py ${fetchPython}/bin/python3 -c \
      'import httpx2; from tqdm.auto import tqdm; from loom.model.fetch_hf import HuggingFace; HuggingFace()'
    runHook postInstallCheck
  '';

  passthru = { inherit deps pnpmDeps revision; };

  meta = {
    description = "AMD Loom model serving tools (loom-serve, amdf-info, loom-fetch)";
    homepage = "https://github.com/ROCm/hrx-system";
    license = with lib.licenses; [
      asl20
      llvm-exception
    ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "loom-serve";
  };
}
