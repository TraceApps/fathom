{
  description = "An all-in-one Jellyfin client, with optional Seerr requests, a built-in YouTube player, and Sonarr, Radarr and Lidarr";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
  };

  outputs = inputs:
    let
      # Fathom's desktop target on Nix is Linux only, so evaluate for the Linux
      # systems rather than every platform nixpkgs exposes.
      linuxPkgs = inputs.nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ] (system: inputs.nixpkgs.legacyPackages.${system});
    in
    {
      packages = builtins.mapAttrs (system: pkgs: rec {
        default = fathom;

        # flutter347 (Dart 3.13), not an older one: background_downloader 9.6
        # and later need Dart 3.13, and CI builds on Flutter 3.47 too. Keep this
        # in step with .github/workflows when the SDK floor moves.
        fathom = pkgs.flutter347.buildFlutterApplication (finalAttrs: {
          pname = "fathom";
          version = "0.13.1";

          src = ./.;

          buildInputs = with pkgs; [ mpv ];

          autoPubspecLock = ./pubspec.lock;

          # ffmpeg_kit_flutter_new_audio is used on Android only. Its Linux
          # build downloads a prebuilt FFmpegKit (x86_64 only), which the Nix
          # sandbox can't do and which Fathom never loads on Linux, so drop that
          # part of its CMakeLists.txt, as the AppImage and Windows builds in CI
          # do (.github/workflows/appimage.yml). The glue library still builds.
          customSourceBuilders.ffmpeg_kit_flutter_new_audio =
            { version, src, ... }:
            pkgs.stdenv.mkDerivation {
              pname = "ffmpeg_kit_flutter_new_audio";
              inherit version src;
              inherit (src) passthru;
              installPhase = ''
                runHook preInstall
                cp -r . $out
                chmod -R u+w $out
                sed -i '/^# --- native bundle/,$d' $out/linux/CMakeLists.txt
                echo 'set(ffmpeg_kit_flutter_new_audio_bundled_libraries "" PARENT_SCOPE)' \
                  >> $out/linux/CMakeLists.txt
                runHook postInstall
              '';
            };

          postInstall = ''
            install -Dm644 ${finalAttrs.src}/linux/packaging/icons/fathom-512.png $out/share/icons/hicolor/512x512/apps/app.fathom.player.png
            install -Dm644 ${finalAttrs.src}/linux/packaging/icons/fathom-256.png $out/share/icons/hicolor/256x256/apps/app.fathom.player.png
            install -Dm644 ${finalAttrs.src}/linux/packaging/icons/fathom-128.png $out/share/icons/hicolor/128x128/apps/app.fathom.player.png
            # Named for the app id the window reports (linux/CMakeLists.txt), so
            # the desktop matches Fathom's windows to this entry and its icon.
            install -Dm644 ${finalAttrs.src}/linux/packaging/app.fathom.player.desktop $out/share/applications/app.fathom.player.desktop
            install -Dm644 ${finalAttrs.src}/linux/packaging/app.fathom.player.metainfo.xml $out/share/metainfo/app.fathom.player.metainfo.xml
          '';
        });
      }) linuxPkgs;

      apps =
        let
          mkApp = system: {
            fathom = {
              type = "app";
              program = "${inputs.self.packages.${system}.fathom}/bin/fathom";
            };
          };
        in
        builtins.mapAttrs (system: pkgs: mkApp system) linuxPkgs;

      overlays.default = final: prev: {
        fathom = inputs.self.packages.${final.system}.fathom;
      };

      devShells = builtins.mapAttrs (system: pkgs: {
        default = pkgs.mkShell {
          # mpv provides libmpv, which the app and its tests load.
          packages = with pkgs; [
            flutter347
            dart
            mpv
          ];
        };
      }) linuxPkgs;
    };
}
