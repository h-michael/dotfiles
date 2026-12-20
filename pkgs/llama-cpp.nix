# llama.cpp at a pinned upstream release build, for one GPU backend.
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  pkg-config,
  openssl,
  rocmPackages,
  vulkan-headers,
  vulkan-loader,
  spirv-headers,
  shaderc,
  glslang,
  spirv-tools,
  runCommand,
  python3,
  backend,
  rocmGpuTargets ? [ "gfx1151" ],
}:

assert lib.assertOneOf "backend" backend [
  "vulkan"
  "rocm"
];

let
  # Build number, revision and hash live in ./sources.json, the single
  # source shared with the other custom packages and
  # scripts/update-pkg.sh.
  sources = (lib.importJSON ./sources.json).llama-cpp;

  inherit (sources) rev;
  build = sources.version;
  isRocm = backend == "rocm";

  # The Vulkan backend compiles its shaders with a Shaderc it builds
  # itself, downloading the sources unless given a checkout with its
  # third_party dependencies. Assemble that checkout from the nixpkgs
  # sources of the same projects.
  shadercCheckout = runCommand "shaderc-checkout" { } ''
    cp -r ${shaderc.src} $out
    chmod -R u+w $out
    mkdir -p $out/third_party
    cp -r ${glslang.src} $out/third_party/glslang
    cp -r ${spirv-tools.src} $out/third_party/spirv-tools
    cp -r ${spirv-headers.src} $out/third_party/spirv-headers
    chmod -R u+w $out/third_party
  '';
in
stdenv.mkDerivation {
  pname = "llama-cpp";
  version = "${sources.tagPrefix}${build}";

  src = fetchFromGitHub {
    owner = "ggml-org";
    repo = "llama.cpp";
    inherit rev;
    hash = sources.assets.src.hash;
  };

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
  ]
  ++ lib.optionals (!isRocm) [
    python3
  ];

  buildInputs = [
    openssl
  ]
  ++ (
    if isRocm then
      [
        rocmPackages.clr
        rocmPackages.hipblas
        rocmPackages.rocblas
      ]
    else
      [
        vulkan-headers
        vulkan-loader
      ]
  );

  # The server carries no embedded web UI: both the npm build and the
  # prebuilt assets stay off, so it serves the API only.
  cmakeFlags = [
    "-DGGML_NATIVE=OFF"
    "-DLLAMA_BUILD_EXAMPLES=OFF"
    "-DLLAMA_BUILD_SERVER=ON"
    "-DLLAMA_BUILD_TESTS=OFF"
    "-DLLAMA_BUILD_UI=OFF"
    "-DLLAMA_USE_PREBUILT_UI=OFF"
    "-DLLAMA_BUILD_IS_DEV=OFF"
    "-DLLAMA_OPENSSL=ON"
    "-DBUILD_SHARED_LIBS=ON"
    "-DGGML_CUDA=OFF"
    "-DGGML_CPU_ALL_VARIANTS=ON"
    "-DGGML_BACKEND_DL=ON"
    "-DLLAMA_BUILD_NUMBER=${build}"
    "-DLLAMA_BUILD_COMMIT=${builtins.substring 0 7 rev}"
  ]
  ++ (
    if isRocm then
      [
        "-DGGML_HIP=ON"
        "-DGGML_VULKAN=OFF"
        "-DCMAKE_HIP_COMPILER=${rocmPackages.clr.hipClangPath}/clang++"
        "-DCMAKE_HIP_ARCHITECTURES=${lib.concatStringsSep ";" rocmGpuTargets}"
      ]
    else
      [
        "-DGGML_HIP=OFF"
        "-DGGML_VULKAN=ON"
        "-DGGML_VULKAN_SHADERC_SOURCE_DIR=${shadercCheckout}"
      ]
  );

  # The backend loader looks for its shared libraries in the output bin.
  preConfigure = ''
    cmakeFlagsArray+=("-DGGML_BACKEND_DIR=$out/bin")
  '';

  doCheck = false;

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/llama-server --version
    runHook postInstallCheck
  '';

  meta = {
    description = "LLM inference in C/C++ (${backend} backend)";
    homepage = "https://github.com/ggml-org/llama.cpp";
    license = lib.licenses.mit;
    mainProgram = "llama-server";
    platforms = [ "x86_64-linux" ];
  };
}
