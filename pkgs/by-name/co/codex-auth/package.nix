{
  lib,
  stdenv,
  fetchFromGitHub,
  nix-update-script,
  curl,
  makeBinaryWrapper,
  testers,
  zig_0_17,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "codex-auth";
  version = "0.4.1";

  src = fetchFromGitHub {
    owner = "Loongphy";
    repo = "codex-auth";
    tag = "v${finalAttrs.version}";
    hash = "sha256-s3pmuZm5r2vXLiljgWtr91hKHJAA9F6EMUJub3cmtyk=";
  };

  nativeBuildInputs = [
    zig_0_17.hook
    makeBinaryWrapper
  ];

  # Its tests don't pass in the sandbox: zig 0.17.1 crashes (SIGSEGV)
  # compiling several of them, and three CLI tests expect other output.
  doCheck = false;

  # It runs curl from PATH for its requests, and its tests put a fake curl
  # first in PATH, so curl is added to PATH rather than patched in.
  postInstall = ''
    wrapProgram $out/bin/codex-auth --suffix PATH : ${lib.makeBinPath [ curl ]}
  '';

  passthru = {
    tests.version = testers.testVersion {
      package = finalAttrs.finalPackage;
    };
    updateScript = nix-update-script {
      extraArgs = [ "--version-regex=^v(\\d+\\.\\d+\\.\\d+)$" ];
    };
  };

  meta = {
    description = "CLI for switching Codex accounts";
    homepage = "https://github.com/Loongphy/codex-auth";
    changelog = "https://github.com/Loongphy/codex-auth/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ moeleak ];
    mainProgram = "codex-auth";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
  };
})
