final: prev: {
  # OpenEXR 3.5.4's pyproject.toml pins build ==1.6.1 and
  # scikit-build-core ==1.1.1, but nixos-26.11 ships build 1.5.1 and
  # scikit-build-core 1.0.2, so the pypa build phase aborts on unmet
  # build-system requirements. That breaks immich-ml, which reaches
  # openexr through pillow-jxl-plugin. The shipped versions build
  # openexr fine and its test suite passes, so relax those two pins
  # to the shipped versions; the last substitution keeps nixpkgs'
  # own "==" -> ">=" relaxation for the remaining pin (pybind11).
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pyFinal: pyPrev: {
      openexr = pyPrev.openexr.overridePythonAttrs (_: {
        postPatch = ''
          substituteInPlace pyproject.toml \
            --replace-fail "scikit-build-core==1.1.1" "scikit-build-core>=1.0.2" \
            --replace-fail "build==1.6.1" "build>=1.5.1" \
            --replace-fail "==" ">="
        '';
      });
    })
  ];
}
