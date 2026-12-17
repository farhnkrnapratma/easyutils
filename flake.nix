{
  description = "easyutils: a collection of small, consistent command-line utilities";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      treefmt-nix,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      shellFiles = [
        "*.sh"
        "bin/*"
        "share/completions/bash/*"
      ];
      treefmt = forAllSystems (
        pkgs:
        treefmt-nix.lib.evalModule pkgs {
          projectRootFile = "flake.nix";
          programs.nixfmt.enable = true;
          programs.shfmt = {
            enable = true;
            indent_size = null;
          };
          programs.shellcheck.enable = true;
          settings.formatter.shfmt.includes = shellFiles;
          settings.formatter.shellcheck.includes = shellFiles;
        }
      );
      testInputs =
        pkgs: with pkgs; [
          bash
          coreutils
          findutils
          gnugrep
          gnused
          gawk
          util-linux
          procps
          diffutils
          git
          rsync
          python3
          gnupg
          curl
          gnutar
          gzip
          libb2
          which
        ];
    in
    {
      packages = forAllSystems (
        pkgs:
        let
          default = pkgs.callPackage ./package.nix { src = self; };
          only = tool: default.override { tools = [ tool ]; };
        in
        {
          inherit default;
          run = only "run";
          mnn = only "mnn";
          rnm = only "rnm";
          audit = only "audit";
          hop = only "hop";
        }
      );

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          # The tools in bin/ run straight from the checkout, to try them out.
          shellHook = ''
            export PATH="$PWD/bin:$PATH"
          '';
          # Tools missing on a platform (kcov on macOS) are left out there.
          packages = builtins.filter (pkgs.lib.meta.availableOn pkgs.stdenv.hostPlatform) (
            testInputs pkgs
            ++ (with pkgs; [
              shellcheck
              shfmt
              groff
              reuse
              kcov
              gh
              bun
              # hop: every shell it integrates with, to try it out
              zsh
              fish
              nushell
              elvish
              xonsh
              powershell
              tcsh
              fzf
              lazygit
              tmux
            ])
          );
        };
      });

      formatter = forAllSystems (pkgs: treefmt.${pkgs.stdenv.hostPlatform.system}.config.build.wrapper);

      checks = forAllSystems (pkgs: {
        formatting = treefmt.${pkgs.stdenv.hostPlatform.system}.config.build.check self;
        package = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
        manpages = pkgs.runCommand "easyutils-manpages" { nativeBuildInputs = [ pkgs.groff ]; } ''
          for page in ${self}/share/man/man1/*.1; do
            warnings=$(groff -man -Tutf8 -ww -z "$page" 2>&1)
            if [ -n "$warnings" ]; then
              printf '%s: %s\n' "$page" "$warnings"
              exit 1
            fi
          done
          touch $out
        '';
        tests =
          pkgs.runCommand "easyutils-tests"
            {
              nativeBuildInputs = testInputs pkgs;
            }
            ''
              cp -R ${self} src
              chmod -R u+w src
              cd src
              patchShebangs bin scripts tests
              HOME=$TMPDIR bash tests/run.sh
              touch $out
            '';
      });
    };
}
