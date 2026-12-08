# The toolbox imports this file while evaluating the flake. Keep it in the
# source tree so that `nix flake check --no-build` works on a fresh runner.
args:
let
  # Use the same nixpkgs as CertiRocq's pinned coq-nix-toolbox.
  locked = (builtins.fromJSON (builtins.readFile ../flake.lock)).nodes.certirocq.locked;
  certirocq = builtins.fetchTree locked;
  toolbox = builtins.fetchGit {
    url = "https://github.com/coq-community/coq-nix-toolbox.git";
    rev = import (certirocq.outPath + "/.nix/coq-nix-toolbox.nix");
  };
in import (import (toolbox + "/.nix/nixpkgs.nix")) (args // {
  config.allowUnfreePredicate = p: builtins.elem (p.pname or "") [ "coq9.1-compcert" "compcert" ];
})
