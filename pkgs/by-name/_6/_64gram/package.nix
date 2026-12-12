{
  lib,
  stdenv,
  fetchFromGitHub,
  qt6,
  telegram-desktop,
  withWebkit ? true,
}:

let
  unwrapped = telegram-desktop.unwrapped.overrideAttrs (old: rec {
    pname = "64gram-unwrapped";
    version = "1.2.13";

    src = fetchFromGitHub {
      owner = "TDesktop-x64";
      repo = "tdesktop";
      tag = "v${version}";
      hash = "sha256-hY3WBLNnmb5s4BtVBaQ+A6jNTEqN3k50EFxmpiZlkWQ=";
      fetchSubmodules = true;
    };

    patches = (old.patches or [ ]) ++ lib.optional stdenv.hostPlatform.isDarwin ./64gram-titlebar.patch;

    # Find the Swift SDK overlays needed by the translation provider.
    # Remove after next release
    env.NIX_LDFLAGS = lib.optionalString stdenv.hostPlatform.isDarwin "-L/usr/lib/swift";

    # Some 64gram releases include edit menu roles that Qt 6.11 dropped,
    # and keep those actions working through TextHeuristicRole. Newer
    # releases already avoid the removed roles.
    postPatch = (old.postPatch or "") + ''
      globalMenu=Telegram/SourceFiles/platform/mac/global_menu_mac.mm
      if [ -f "$globalMenu" ] \
        && grep -Fq '#if QT_VERSION >= QT_VERSION_CHECK(6, 8, 0)' "$globalMenu"; then
        substituteInPlace "$globalMenu" \
          --replace-fail '#if QT_VERSION >= QT_VERSION_CHECK(6, 8, 0)' \
                         '#if QT_VERSION >= QT_VERSION_CHECK(6, 8, 0) && QT_VERSION < QT_VERSION_CHECK(6, 11, 0)'
      fi
    '';

    meta = {
      description = "Unofficial Telegram Desktop providing Windows 64bit build and extra features";
      license = lib.licenses.gpl3Only;
      platforms = lib.platforms.all;
      homepage = "https://github.com/TDesktop-x64/tdesktop";
      changelog = "https://github.com/TDesktop-x64/tdesktop/releases/tag/v${version}";
      maintainers = with lib.maintainers; [ clot27 ];
      mainProgram = "64Gram";
    };
  });

  qtPlugins = lib.concatMapStringsSep ", " (pkg: "${pkg}/${qt6.qtbase.qtPluginPrefix}") [
    qt6.qtsvg
    qt6.qtimageformats
    qt6.qtbase
  ];
in
(telegram-desktop.override {
  pname = "64gram";
  inherit unwrapped withWebkit;
}).overrideAttrs
  (
    lib.optionalAttrs stdenv.hostPlatform.isDarwin {
      # On macOS 27, MenuBarAgent rejects the status item after the Qt wrapper
      # calls execv (mismatched PID version). Let Launch Services start 64Gram
      # directly and give Qt the same plugin paths through the app bundle.
      postFixup = ''
        cat > "$out/Applications/${unwrapped.meta.mainProgram}.app/Contents/Resources/qt.conf" <<EOF
        [Paths]
        Plugins = ${qtPlugins}
        EOF
      '';
    }
  )
