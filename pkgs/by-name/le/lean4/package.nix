{
  lib,
  stdenv,
  buildPackages,
  targetPackages,
  bash,
  cmake,
  cctools,
  fetchFromGitHub,
  gitMinimal,
  gmp,
  cadical,
  leangz,
  makeWrapper,
  openssl,
  pkg-config,
  libuv,
  enableMimalloc ? true,
  perl,
  versionCheckHook,
}:
let
  cadical' = cadical.override { version = "2.1.3"; };

  # Stage 1, the Lean that is installed, is compiled by stage 0, which is
  # built first for the host. When the build platform cannot run that, stage
  # 1 is compiled by lean4 for the build platform instead.
  crossCompiling = !stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  # The C compiler that the installed leanc and lean.mk use: the one that
  # built Lean, unless that runs only on the build platform.
  hostCC = targetPackages.stdenv.cc;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "lean4";
  version = "4.35.0";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "leanprover";
    repo = "lean4";
    tag = "v${finalAttrs.version}";
    hash = "sha256-WjyIRo2BvfnNq13r+YSnTc6VaYupKJIsgfQhFBMa0aU=";
  };

  postPatch =
    let
      pattern = "\${LEAN_BINARY_DIR}/../mimalloc/src/mimalloc";
    in
    ''
      substituteInPlace \
        src/CMakeLists.txt \
        src/runtime/CMakeLists.txt \
        stage0/src/CMakeLists.txt \
        stage0/src/runtime/CMakeLists.txt \
        --replace-fail '${pattern}' '${finalAttrs.mimalloc-src}'
    ''
    # Remove tests that fails in sandbox.
    # It expects `sourceRoot` to be a git repository.
    + ''
      rm -rf src/lake/examples/git/
    ''
    # On Linux, libleanshared is stripped with whatever `strip` is in PATH.
    # The installed lean.mk archives with the ar that built Lean.
    + lib.optionalString crossCompiling ''
      substituteInPlace src/stdlib.make.in \
        --replace-fail 'strip --strip-unneeded' '${stdenv.cc.targetPrefix}strip --strip-unneeded'
      substituteInPlace src/lean.mk.in \
        --replace-fail '@CMAKE_AR@' '${lib.getExe' hostCC "${hostCC.targetPrefix}ar"}'
    '';

  preConfigure = ''
    patchShebangs stage0/src/bin/ src/bin/
  ''
  # Lake, which builds the libraries of stage 1, archives them with `ar`
  # unless LEAN_AR names another.
  + lib.optionalString crossCompiling ''
    export LEAN_AR=${stdenv.cc.targetPrefix}ar
  '';

  nativeBuildInputs = [
    cadical'
    cmake
    pkg-config
    makeWrapper
    leangz # Provides leantar
    gitMinimal
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    cctools.libtool
  ];

  buildInputs = [
    gmp
    libuv
    openssl
  ]
  # For leanmake's shebang.
  ++ lib.optionals crossCompiling [
    bash
  ];

  postInstall = ''
    wrapProgram $out/bin/lean \
      --prefix PATH : ${cadical'}/bin
  ''
  # preConfigure gave leanmake the build platform's bash, for the build.
  + lib.optionalString crossCompiling ''
    patchShebangs --update --host $out/bin/leanmake
  '';

  nativeCheckInputs = [
    gitMinimal
    perl
  ];

  # Using a vendored version rather than nixpkgs' version to match the exact version required by
  # Lean.  Apparently, even a slight version change can impact greatly the final performance.
  mimalloc-src = fetchFromGitHub {
    owner = "microsoft";
    repo = "mimalloc";
    tag = "v3.4.5";
    hash = "sha256-vNVZw2YsDkf0GcdFTNb/fXMQLQYvoc8P425LupPShpo=";
  };

  cmakeFlags = [
    (lib.cmakeBool "USE_GITHASH" false)
    (lib.cmakeBool "INSTALL_LICENSE" false)
    (lib.cmakeBool "INSTALL_CADICAL" false)
    (lib.cmakeBool "USE_MIMALLOC" enableMimalloc)
    (lib.cmakeFeature "FETCHCONTENT_SOURCE_DIR_MIMALLOC" finalAttrs.mimalloc-src.outPath)
  ]
  ++ lib.optionals crossCompiling [
    # No stage 0: stage 1 is compiled by lean4 for the build platform.
    (lib.cmakeFeature "STAGE1_PREV_STAGE" "${buildPackages.lean4}")
    # The leantar to install; else it is the one in PATH, for the build platform.
    (lib.cmakeFeature "LEANTAR" "${lib.getExe' leangz "leantar"}")
    (lib.cmakeFeature "STAGE1_LEANC_CC" (lib.getExe' hostCC "${hostCC.targetPrefix}cc"))
  ];

  nativeInstallCheckInputs = [
    versionCheckHook
  ];
  doInstallCheck = true;

  meta = {
    description = "Automatic and interactive theorem prover";
    homepage = "https://leanprover.github.io/";
    changelog = "https://github.com/leanprover/lean4/blob/${finalAttrs.src.tag}/RELEASES.md";
    license = lib.licenses.asl20;
    platforms = lib.platforms.all;
    maintainers = with lib.maintainers; [
      danielbritten
      jthulhu
      nadja-y
      niklashh
    ];
    mainProgram = "lean";
  };
})
