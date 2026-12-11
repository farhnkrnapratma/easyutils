{
  lib,
  stdenvNoCC,
  bash,
  makeWrapper,
  installShellFiles,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  gawk,
  util-linux,
  procps,
  src,
  tools ? [
    "run"
    "mnn"
    "rnm"
    "audit"
  ],
}:

let
  versionFile = lib.replaceStrings [ "\n" ] [ " " ] (builtins.readFile ./lib/std/version.sh);
  version = builtins.head (builtins.match ".*EASYUTILS_VERSION=([0-9][0-9a-z.-]*).*" versionFile);
  known = [
    "run"
    "mnn"
    "rnm"
    "audit"
  ];
  unknown = lib.subtractLists known tools;
in
assert lib.assertMsg (unknown == [ ]) "easyutils: unknown tools: ${toString unknown}";
assert lib.assertMsg (tools != [ ]) "easyutils: select at least one tool";
stdenvNoCC.mkDerivation {
  pname = "easyutils";
  inherit version src;

  nativeBuildInputs = [
    makeWrapper
    installShellFiles
  ];
  buildInputs = [ bash ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/easyutils
    cp -R lib $out/share/easyutils/lib
    for tool in ${lib.escapeShellArgs tools}; do
      install -Dm755 bin/$tool $out/bin/$tool
      installManPage share/man/man1/$tool.1
      installShellCompletion --cmd $tool \
        --bash share/completions/bash/$tool \
        --zsh share/completions/zsh/_$tool \
        --fish share/completions/fish/$tool.fish
      install -Dm644 share/completions/nu/$tool.nu $out/share/nushell/completions/$tool.nu
    done
    installManPage share/man/man1/easyutils.1
    runHook postInstall
  '';

  postFixup = ''
    for tool in ${lib.escapeShellArgs tools}; do
      wrapProgram $out/bin/$tool --suffix PATH : ${
        lib.makeBinPath [
          coreutils
          findutils
          gnugrep
          gnused
          gawk
          util-linux
          procps
        ]
      }
    done
  '';

  meta = {
    description = "Consistent Bash utilities: run (task runner), mnn (package updates), rnm (rename), audit (permissions)";
    homepage = "https://github.com/farhnkrnapratma/easyutils";
    license = with lib.licenses; [
      mit
      asl20
    ];
    platforms = lib.platforms.unix;
    mainProgram = builtins.head tools;
  };
}
