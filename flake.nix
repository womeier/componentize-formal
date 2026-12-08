{
  description = "componentize-formal";

  inputs = {
    # Pinned to the exact nixpkgs revision that coq-nix-toolbox pins
    # (.nix/nixpkgs.nix at toolbox rev 39f7d7aa, which CertiRocq's own CI uses),
    # so CertiRocq and its heavy dependencies (MetaRocq, CompCert) are the exact
    # store paths that coq-community CI has already pushed to
    # coq-community.cachix.org -- nothing has to be built locally.
    # Do not bump this to nixpkgs-unstable: any later revision rebuilds MetaRocq.
    nixpkgs.url = "github:NixOS/nixpkgs/fb9c9907f7655e040a5fedc979c80d386d7e7813";

    # flake.lock pins the native Wasm string and float backend by revision.
    certirocq = {
      url = "github:womeier-bot/certirocq/wasm-verified-strings-and-floats";
      flake = false;
    };
  };

  nixConfig = {
    extra-substituters = [
      "https://womeier.cachix.org"
      "https://coq-community.cachix.org"
      "https://coq.cachix.org"
      "https://metarocq.cachix.org"
    ];
    extra-trusted-public-keys = [
      "womeier.cachix.org-1:0R8+V2ZDOk7mKAA+hF2VulnUoM3Qh8jmeDkcV8gw2Rs="
      "coq-community.cachix.org-1:WBDHojv8FM6nI4ZMh43X+2g6j4WpAn+dFhjhWmLCgnA="
      "coq.cachix.org-1:5QW/wwEnD+l2jvN6QRbRRsa4hBHG3QiQQ26cxu1F5tI="
      "metarocq.cachix.org-1:lxAsIEhIjsuVfPVdMQ4maAcYbQNUO9MsJQvxlozoZY0="
    ];
  };

  outputs = { self, nixpkgs, certirocq }:
    let
      lib = nixpkgs.lib;

      # No x86_64-darwin: nixpkgs 26.11, which the pin above is, dropped it, so
      # claiming it here only produces an evaluation error on an Intel Mac.
      systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];

      # CertiRocq pulls in CompCert, whose license (inria-compcert) is unfree in
      # nixpkgs, so it has to be allowed explicitly.
      pkgsFor = system: import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg: lib.getName pkg == "compcert";
      };

      forAllSystems = f: lib.genAttrs systems (system: f (pkgsFor system));

      # Rocq plugins in one shell must share the compiler's OCaml and Rocq.
      rocqPkgs = pkgs: (certirocqFor pkgs).setup.instances.default.pkgs.coqPackages;
      readFileFor = pkgs: (rocqPkgs pkgs).callPackage ./nix/rocq-read-file.nix {};
      # Use the same Dune package and dependency set as the compiler's own CI.
      certirocqFor = pkgs: let toolbox = builtins.fetchGit {
        url = "https://github.com/coq-community/coq-nix-toolbox.git";
        rev = import (certirocq + "/.nix/coq-nix-toolbox.nix");
      }; in import toolbox {
        src = certirocq.outPath;
        config.src = certirocq.outPath;
        # Supply hashes for the CI bundle's two fetchTarball dependencies.
        # Keeping their source store paths identical reuses the CI derivation.
        config.bundles = lib.recursiveUpdate (import (certirocq + "/.nix/config.nix")).bundles {
          default.coqPackages = {
            metarocq.override.version = toString (builtins.fetchTarball {
              url = "https://github.com/MetaRocq/metarocq/archive/${lib.trim (builtins.readFile (certirocq + "/metarocq-rev"))}.tar.gz";
              sha256 = "sha256-A3jFHuC3+qED40vzMdsHXGv+oLZBNwu4ehEgYC3E00Y=";
            });
            wasmcert.override.version = toString (builtins.fetchTarball {
              url = "https://github.com/WasmCert/WasmCert-Coq/archive/v2.2.1.tar.gz";
              sha256 = "sha256-RtJXfaX/04+BuMWjnq6PKOyNm5Ed5v/ZP71C9Q8iSVk=";
            });
          };
        };
        config.nixpkgs = ./nix/certirocq-nixpkgs.nix;
        system = pkgs.stdenv.hostPlatform.system;
        inNixShell = false;
      };

      # The component toolchain. wasm-tools assembles the component from the
      # generated text and comes from the pin above, so it is a cache hit
      # rather than a build. bindgen is pinned against the wit-parser
      # version matching this wasm-tools, so WIT parsing and canonical-ABI
      # layout are literally the same code the component assembly uses --
      # `checks.abi-version` holds that pinning to its word.
      componentTools = pkgs: [
        pkgs.wasm-tools   # 1.254.0
        pkgs.wasmtime     # 47.0.2
      ];

      # `wkg` fetches examples/wasi-http's dependency tree from the digests in
      # its wkg.lock, which is what keeps that tree traceable to upstream
      # instead of hand-copied. Dev shells only: fetching needs a network, so
      # no check runs it -- `make check-wit` there works off what is on disk.
      witTools = pkgs: [ pkgs.wkg ];  # 0.15.1

      rustTools = pkgs: [
        pkgs.cargo        # 1.97.0
        pkgs.rustc
        pkgs.clippy
        pkgs.rustfmt
      ];

      # The checks under checks/ are Python, and meant to be runnable by hand.
      scriptTools = pkgs: [ pkgs.python3 ];

      # TODO.md comes along because the test suite asserts that every rejection
      # code the gate can emit has a section there. Paths are listed explicitly
      # so the build doesn't rebuild on unrelated changes.
      bindgenSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./bindgen/Cargo.toml
          ./bindgen/Cargo.lock
          ./bindgen/src
          ./bindgen/tests
          ./bindgen/wit          # the shipped certirocq:abi package
          ./TODO.md
        ];
      };

      bindgenFor = pkgs: pkgs.rustPlatform.buildRustPackage {
        pname = "componentize-formal";
        version = "0.1.0";

        src = bindgenSrc;
        sourceRoot = "source/bindgen";

        cargoLock.lockFile = ./bindgen/Cargo.lock;
        meta.description =
          "Turn a WIT world into a Wasm component backed by CertiRocq's verified Wasm backend";
      };
    in {
      packages = forAllSystems (pkgs: rec {
        certirocq = certirocqFor pkgs;
        metarocq = (rocqPkgs pkgs).metarocq;
        compcert = (rocqPkgs pkgs).compcert;          # 3.17

        componentize-formal = bindgenFor pkgs;
        rocq-read-file = readFileFor pkgs;

        default = certirocq;
      });

      # Everything CI enforces lives here, so `nix flake check` locally and CI
      # run the same thing.
      checks = forAllSystems (pkgs: let
        bindgen = bindgenFor pkgs;
      in {
        # Building the package runs the 31 integration and 8 unit tests in the
        # sandbox, which is stricter than `cargo test` in a checkout: it has
        # caught files missing from `bindgenSrc` that the checkout still had.
        componentize-formal = bindgen;
        read-file = pkgs.runCommand "component-binary-import" {
          nativeBuildInputs = [ (rocqPkgs pkgs).coq (rocqPkgs pkgs).coq.ocamlPackages.findlib (readFileFor pkgs) ];
        } ''
          mkdir artifacts
          cp ${./checks/veriffi/artifacts/plus1/rocq-plus1.comp.wasm} artifacts/component.wasm
          cat > Check.v <<'EOF'
          From ReadFile Require Import ReadFile.
          From Stdlib Require Import PArray Uint63.
          From Check.artifacts Extra Dependency "component.wasm" as component.
          ReadFileBytes component As raw.
          Example component_magic : PArray.get raw 1%uint63 = Byte.x61.
          Proof. reflexivity. Qed.
          EOF
          rocq compile -Q . Check Check.v
          touch $out
        '';

        clippy = bindgen.overrideAttrs (old: {
          pname = "${old.pname}-clippy";
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.clippy ];
          buildPhase = "cargo clippy --all-targets -- --deny warnings";
          doCheck = false;
          installPhase = "touch $out";
        });

        # `cargo fmt` rather than bare `rustfmt` so the edition comes from
        # Cargo.toml instead of being restated here.
        fmt = pkgs.runCommand "componentize-formal-fmt"
          { nativeBuildInputs = [ pkgs.cargo pkgs.rustfmt ]; } ''
            cp -r ${bindgenSrc}/bindgen crate
            chmod -R u+w crate
            export CARGO_HOME=$PWD/.cargo
            cd crate
            cargo fmt --check
            touch $out
          '';

        # Both scripts run standalone in `nix develop` too, and say what
        # they concluded rather than only whether they passed.
        abi-version = pkgs.runCommand "abi-version-match"
          { nativeBuildInputs = [ pkgs.python3 pkgs.wasm-tools ]; } ''
            python3 ${./checks/abi_version.py} --lock ${./bindgen/Cargo.lock}
            touch $out
          '';

        # Layer 1 of representation conformance (TODO.md#representation):
        # compile a dull function with the real CertiRocq and read back every
        # claim in repr.rs that is visible without running the module. repr.rs's
        # own unit tests cannot catch the backend moving underneath them.
        representation = pkgs.runCommand "representation-conformance"
          {
            nativeBuildInputs = [
              (rocqPkgs pkgs).coq
              (certirocqFor pkgs)
              pkgs.python3
              pkgs.wasm-tools
            ];
          } ''
            python3 ${./checks/representation.py} \
              --rocq-source ${./checks/rocq/exports.v} \
              --constructor-source ${./checks/rocq/constructors.v} \
              --measured ${./bindgen/src/measured.rs} \
              --repr ${./bindgen/src/repr.rs}
            touch $out
          '';

        # Layer 2 of the same thing: the module has to *run*. One generated
        # world per representation per position, compiled with the real
        # CertiRocq, merged with its generated adapter and invoked -- which is
        # the one step the stub path cannot take, because a stub is written
        # against the same repr.rs the adapter is and agrees with it by
        # construction. Also the only place the out-of-memory channel fires on
        # a real allocator rather than a poisoned bump pointer.
        #
        # `${./checks}/backend.py` rather than `${./checks/backend.py}`
        # because it imports the representation list out of roundtrip.py,
        # which has to be beside it in the store.
        backend = pkgs.runCommand "backend-behaviour"
          {
            nativeBuildInputs = [
              (rocqPkgs pkgs).coq
              (certirocqFor pkgs)
              pkgs.python3
              pkgs.gnumake
              pkgs.wasm-tools
              pkgs.wasmtime
            ];
          } ''
            python3 ${./checks}/backend.py \
              --generator ${bindgen}/bin/componentize-formal \
              --cases ${./checks}/backend \
              --plan ${./bindgen/src/emit/plan.rs}
            touch $out
          '';

        # The generator against the hand-written examples: same code, then the
        # same answers out of a component assembled from what it wrote. The
        # examples are never regenerated -- they were written and run before
        # the emitter existed, which is what makes them a reference. For the
        # ones written ahead of the gate it checks the refusal instead: the
        # right rejection code, and nothing written.
        #
        # `${./checks}/generated.py` rather than `${./checks/generated.py}`
        # because it imports the expectations from `smoke.py`, which has to be
        # beside it in the store.
        generated = pkgs.runCommand "generated"
          {
            nativeBuildInputs = [
              pkgs.python3
              pkgs.gnumake
              pkgs.wasm-tools
              pkgs.wasmtime
            ];
          } ''
            python3 ${./checks}/generated.py \
              --generator ${bindgen}/bin/componentize-formal \
              --examples ${./examples} \
              --fixtures ${./bindgen/tests/wit/good}
            touch $out
          '';

        # The two conversions in emit/convert.rs, composed both ways and run.
        # An export adapter uses each direction in one position only; the
        # other order is what a function import will need
        # (TODO.md#imports), and nothing in the repository runs it yet. This
        # does, over every world in the good fixture set.
        roundtrip = pkgs.runCommand "roundtrip"
          {
            nativeBuildInputs = [
              pkgs.python3
              pkgs.wasmtime
            ];
          } ''
            python3 ${./checks/roundtrip.py} \
              --generator ${bindgen}/bin/componentize-formal \
              --fixtures ${./bindgen/tests/wit/good} \
              --plan ${./bindgen/src/emit/plan.rs}
            touch $out
          '';

        # Assembles each example into a component and checks what it answers.
        # Needs no Rocq: the examples link against `stub/`, which stands in for
        # the backend's output, so this runs on every push while
        # `checks.representation` is what holds the stub to the real thing.
        smoke = pkgs.runCommand "smoke"
          {
            nativeBuildInputs = [
              pkgs.python3
              pkgs.gnumake
              pkgs.wasm-tools
              pkgs.wasmtime
            ];
          } ''
            python3 ${./checks/smoke.py} --examples ${./examples} \
              --artifacts ${./checks/veriffi/artifacts}
            touch $out
          '';
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            (rocqPkgs pkgs).coq
            (certirocqFor pkgs)
            pkgs.rust-analyzer
            (readFileFor pkgs)
            (rocqPkgs pkgs).coq.ocamlPackages.findlib
          ] ++ rustTools pkgs ++ componentTools pkgs ++ scriptTools pkgs
            ++ witTools pkgs;
        };

        # The same shell without the Rocq package set, for working on the
        # generator alone -- CertiRocq is a long substitution to wait on when
        # nothing you are about to run needs it.
        bindgen = pkgs.mkShell {
          packages = [ pkgs.rust-analyzer ]
            ++ rustTools pkgs ++ componentTools pkgs ++ scriptTools pkgs
            ++ witTools pkgs;
        };
      });
    };
}
