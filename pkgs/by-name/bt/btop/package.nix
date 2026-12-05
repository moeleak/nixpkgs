{
  lib,
  config,
  stdenv,
  fetchFromGitHub,
  fetchpatch,
  cmake,
  removeReferencesTo,
  autoAddDriverRunpath,
  apple-sdk_15,
  versionCheckHook,
  nix-update-script,
  rocmPackages,
  cudaSupport ? config.cudaSupport,
  rocmSupport ? config.rocmSupport,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "btop";
  version = "1.4.8";

  strictDeps = true;
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "aristocratos";
    repo = "btop";
    tag = "v${finalAttrs.version}";
    hash = "sha256-NujxQ6d8K+cRlwPfcoJk9XC0GDeh6Omx8x+WkCbxTcs=";
  };

  patches = [
    # On Linux, btop finds the fields of /proc/PID/stat by skipping as many
    # spaces as the process's name had when btop first listed it. A kworker's
    # name ends in the workqueue it ran last, and some have spaces ("rtw88_sdio:
    # tx wq"), so the fields shift and the worker shows the most CPU btop allows
    # (400% on four cores), with a wrong memory size and thread count.
    # https://github.com/aristocratos/btop/pull/1856, not merged yet
    (fetchpatch {
      name = "btop-proc-stat-after-rename.patch";
      url = "https://github.com/aristocratos/btop/commit/f338375116a7ea3c8566fe39a5e69828e0992c7e.patch";
      hash = "sha256-CTrK7HpWSJjtrBAnSKfQ5Txc8p/TI+PR7FoyKZPvObA=";
    })
  ];

  nativeBuildInputs = [
    cmake
  ]
  ++ lib.optionals cudaSupport [
    autoAddDriverRunpath
  ];

  buildInputs = lib.optionals stdenv.hostPlatform.isDarwin [
    apple-sdk_15
  ];

  installFlags = [ "PREFIX=$(out)" ];

  # fix build on darwin (see https://github.com/NixOS/nixpkgs/pull/422218#issuecomment-3039181870 and https://github.com/aristocratos/btop/pull/1173)
  cmakeFlags = [
    (lib.cmakeBool "BTOP_LTO" (!stdenv.hostPlatform.isDarwin))
    (lib.cmakeBool "BTOP_STATIC" (stdenv.hostPlatform.isStatic))
    (lib.cmakeBool "BTOP_FORTIFY" (!stdenv.hostPlatform.isStatic))
  ];

  hardeningDisable = lib.optionals stdenv.hostPlatform.isStatic [ "fortify" ];

  postInstall = ''
    ${removeReferencesTo}/bin/remove-references-to -t ${stdenv.cc.cc} $(readlink -f $out/bin/btop)
  '';

  postPhases = lib.optionals rocmSupport [ "postPatchelf" ];
  postPatchelf = lib.optionalString rocmSupport ''
    patchelf --add-rpath ${lib.getLib rocmPackages.rocm-smi}/lib $out/bin/btop
  '';

  nativeInstallCheckInputs = [ versionCheckHook ];
  doInstallCheck = true;

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Monitor of resources";
    homepage = "https://github.com/aristocratos/btop";
    changelog = "https://github.com/aristocratos/btop/blob/v${finalAttrs.version}/CHANGELOG.md";
    license = lib.licenses.asl20;
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
    maintainers = with lib.maintainers; [
      khaneliman
      rmcgibbo
      ryan4yin
      sigmasquadron
    ];
    mainProgram = "btop";
  };
})
