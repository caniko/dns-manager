{
  description = "Declarative DNS data → BIND zonefiles and octoDNS, resolved and rendered in Rust";

  inputs = {
    harbor-rs.url = "git+https://github.com/caniko/harbor-rs.git?ref=trunk&rev=d43ae828e6c33744f744b1d84df8e632c6cee4a9";

    nixpkgs.follows = "harbor-rs/nixpkgs";
    rust-overlay.follows = "harbor-rs/rust-overlay";
    crane.follows = "harbor-rs/crane";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";

    git-hooks.url = "github:cachix/git-hooks.nix";
    git-hooks.inputs.nixpkgs.follows = "nixpkgs";

    plinth = {
      # Includes Harbor's private build-scoped cache fallback for hosted docs.
      url = "git+https://github.com/caniko/plinth.git?ref=trunk&rev=189572e2740296244ac5ebd2f6a6d3ed0c767cf0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-manager-core = {
      url = "git+https://github.com/caniko/nix-manager-core";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "rust-overlay";
      inputs.crane.follows = "crane";
      inputs.treefmt-nix.follows = "treefmt-nix";
      inputs.git-hooks.follows = "git-hooks";
      inputs.harbor-rs.follows = "harbor-rs";
    };
  };

  outputs = inputs: import ./nix inputs;
}
