{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libdrm,
  libGL,
  libgbm,
  libX11,
  libXcomposite,
  libXcursor,
  libXdamage,
  libXext,
  libXfixes,
  libXi,
  libxkbcommon,
  libXrandr,
  libXrender,
  libXScrnSaver,
  libXtst,
  libxcb,
  libuuid,
  libxml2,
  nspr,
  nss,
  pango,
  pipewire,
  systemd,
  wayland,
  vulkan-loader,
  libpulseaudio,
  libkrb5,
  xdg-utils,
}:

let
  version = (builtins.fromJSON (builtins.readFile ./version.json)).version;

  archMap = {
    x86_64-linux = "amd64";
    aarch64-linux = "arm64";
  };

  hashMap = {
    x86_64-linux = "sha256-8yjzycZlOgNwX14uuWLpgZgYPzMggWq+EzzZyLlLDQ4="; # desktop-amd64
    aarch64-linux = "sha256-zFci+ofuaq3Wyrn4KQW3Qh8kCSYezpv1h9VFu5P0/8U="; # desktop-arm64
  };

  system = stdenv.hostPlatform.system;
  arch = archMap.${system} or (throw "Unsupported system: ${system}");
  hash = hashMap.${system} or (throw "Unsupported system: ${system}");

  runtimeLibs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libdrm
    libGL
    libgbm
    libX11
    libXcomposite
    libXcursor
    libXdamage
    libXext
    libXfixes
    libXi
    libxkbcommon
    libXrandr
    libXrender
    libXScrnSaver
    libXtst
    libxcb
    libuuid
    libxml2
    nspr
    nss
    pango
    pipewire
    systemd
    wayland
    vulkan-loader
    libpulseaudio
    libkrb5
    stdenv.cc.cc
  ];
in

stdenv.mkDerivation {
  pname = "opencode-desktop";
  inherit version;

  src = fetchurl {
    url = "https://github.com/anomalyco/opencode/releases/download/v${version}/opencode-desktop-linux-${arch}.deb";
    inherit hash;
  };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  # The musl prebuilts ship libc.musl-*.so.1 SONAMEs that autoPatchelfHook can't
  # resolve on glibc systems. They aren't loaded at runtime on the host libc anyway.
  autoPatchelfIgnoreMissingDeps = [ "libc.musl-*.so.*" ];

  buildInputs = runtimeLibs;

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    # Copy application files. Upstream v2.6.3+ ships the real binary at
    # usr/bin/opencode and turns opt/OpenCode/ai.opencode into a relative
    # symlink (../../usr/bin/opencode), which would dangle if copied verbatim.
    mkdir -p $out/opt/opencode-desktop
    if [ -d opt/OpenCode ]; then
      cp -r opt/OpenCode/* $out/opt/opencode-desktop/
    fi
    if [ -f usr/bin/opencode ] && [ ! -L usr/bin/opencode ]; then
      rm -f $out/opt/opencode-desktop/ai.opencode
      install -Dm755 usr/bin/opencode $out/opt/opencode-desktop/ai.opencode
    fi

    # Copy shared assets if present
    if [ -d usr/share ]; then
      mkdir -p $out/share
      cp -r usr/share/* $out/share/
    fi

    # Fix desktop file paths (Exec)
    if [ -d "$out/share/applications" ]; then
      for desktop in $out/share/applications/*.desktop; do
        [ -f "$desktop" ] || continue
        substituteInPlace "$desktop" \
          --replace-quiet /usr/bin/opencode $out/bin/opencode-desktop \
          --replace-quiet /opt/OpenCode/ai.opencode $out/bin/opencode-desktop \
          --replace-quiet /opt/OpenCode/ $out/opt/opencode-desktop/
        if grep -Eq '^Exec=(/usr/bin/opencode|/opt/OpenCode/)' "$desktop"; then
          echo "ERROR: unrewritten Exec= path in $desktop" >&2
          exit 1
        fi
      done
    fi

    # Wrap the binary
    mkdir -p $out/bin
    makeWrapper $out/opt/opencode-desktop/ai.opencode $out/bin/opencode-desktop \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]}

    runHook postInstall
  '';

  meta = {
    description = "OpenCode Desktop - AI-powered IDE";
    homepage = "https://opencode.ai";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    mainProgram = "opencode-desktop";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
