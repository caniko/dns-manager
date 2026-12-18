# Flake outputs assembly — delegates to nix-manager-core's reusable scaffold
# for generic outputs (package, checks, devShells, treefmt) and provides
# domain-specific outputs (module, collect/generate, docs, website, apps) via
# extraOutputs.
{
  self,
  nixpkgs,
  harbor-rs,
  rust-overlay,
  treefmt-nix,
  git-hooks,
  nix-manager-core,
  plinth,
  ...
}:
nix-manager-core.lib.mkManagerOutputs {
  inherit self nixpkgs harbor-rs rust-overlay treefmt-nix git-hooks;
  crateName = "dns-manager";
  srcDir = ../.;

  extraDevShellPackages = pkgs: with pkgs; [bind octodns mdbook];

  extraOutputs = {
    self,
    lib,
    forAllSystems,
    pkgsFor,
    cargoFor,
  }: let
    module = import ./module.nix;
    collect = import ./collect.nix {inherit lib;};
    checkDdnsExclusions = import ./ddns-exclusions.nix {inherit lib;};
    ddnsChecks = import ./ddns-checks.nix {inherit lib checkDdnsExclusions;};
  in {
    nixosModules = {
      dns = module;
      default = module;
    };

    lib = {
      inherit collect checkDdnsExclusions;
      inherit (ddnsChecks) collectDdnsRecords formatDdnsExclusionIssue mkDdnsExclusionChecks;
      generate = pkgs:
        import ./generate.nix {
          inherit lib pkgs;
          dns-manager = (cargoFor pkgs.buildPackages.stdenv.hostPlatform.system).package;
        };
    };

    packages = forAllSystems (system:
      if system == "x86_64-darwin"
      then {}
      else let
        pkgs = pkgsFor system;
        website = plinth.lib.${system}.mkProjectSite {
          pname = "dns-manager-website";
          domain = "dns-manager.tartanoglu.com";
          configPath = ../website/plinth-project.toml;
          docsPackage = self.packages.${system}.docs;
        };
      in {
        docs = import ./docs.nix {inherit pkgs lib module;};
        inherit website;
        site = website;
      });

    checks = forAllSystems (system: let
      pkgs = pkgsFor system;
      cargo = cargoFor system;
      serializerFixture = import ./to-pkl-test.nix {inherit lib;};
    in {
      dns-ddns-exclusions = assert import ./ddns-exclusions-test.nix {
        inherit checkDdnsExclusions;
        inherit (ddnsChecks) collectDdnsRecords formatDdnsExclusionIssue;
      };
        pkgs.runCommand "dns-ddns-exclusions" {} "touch \"$out\"";
      dns-ddns-exclusion-checks-smoke = let
        generated = ddnsChecks.mkDdnsExclusionChecks {
          inherit pkgs;
          ip4Domains = ["example.test" "wg.example.test"];
          ip6Domains = ["example.test"];
          ddnsHosts = [
            {
              fqdn = "dyn.other.test";
              families = ["ipv4" "ipv6"];
            }
          ];
          zones = {
            "example.test".exclude = [
              {
                name = "@";
                type = "A";
              }
              {
                name = "@";
                type = "AAAA";
              }
              {
                name = "wg";
                type = "A";
              }
            ];
            "other.test".excludeRecords = [
              {
                name = "dyn";
                type = "A";
              }
              {
                name = "dyn";
                type = "AAAA";
              }
            ];
          };
          checkPrefix = "fixture";
        };
      in
        pkgs.runCommand "dns-ddns-exclusion-checks-smoke" {} ''
          test -e ${generated.fixture-ddns-covered-by-excludes}
          test -e ${generated.fixture-excludes-trace-to-ddns}
          touch "$out"
        '';
      # Pkl's default capability client eagerly loads native TLS roots even
      # for local source evaluation. Sandbox tests need an explicit CA bundle.
      nextest = cargo.craneLib.cargoNextest (cargo.commonArgs
        // {
          inherit (cargo) cargoArtifacts;
          # The external-config regression reads the example and its schema
          # from disk; Crane's Cargo-only filter excludes both Pkl files.
          src = lib.cleanSourceWith {
            src = ../.;
            filter = path: type:
              cargo.craneLib.filterCargoSources path type
              || lib.hasSuffix ".pkl" path;
          };
          partitions = 1;
          partitionType = "count";
          cargoNextestExtraArgs = "--no-tests pass";
          env = (cargo.commonArgs.env or {}) // {SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";};
        });
      nix-to-pkl-special-dns-keys = pkgs.runCommand "nix-to-pkl-special-dns-keys" {} ''
        cat > actual.pkl <<'EOF'
        ${serializerFixture}
        EOF
        grep -F '["tartanoglu.com"]' actual.pkl >/dev/null
        grep -F '[""]' actual.pkl >/dev/null
        grep -F '["_dmarc"]' actual.pkl >/dev/null
        grep -F '["mail._domainkey"]' actual.pkl >/dev/null
        touch "$out"
      '';
    });

    apps = forAllSystems (system:
      if system == "x86_64-darwin"
      then {}
      else {
        deploy-pages = plinth.lib.${system}.mkDeployPagesApp {
          domain = "dns-manager.tartanoglu.com";
        };
      });

    devShells = forAllSystems (system:
      if system == "x86_64-darwin"
      then {}
      else let
        pkgs = pkgsFor system;
        toolchain = harbor-rs.lib.mkToolchain {
          inherit pkgs;
          toolchainProfile = "nightly";
        };
        cross = harbor-rs.lib.mkCross {inherit pkgs system;};
      in {
        docs = harbor-rs.lib.mkDocsShell {
          inherit pkgs cross;
          inherit (toolchain) craneLib;
          packages = with pkgs; [
            bind
            mdbook
            octodns
            plinth.packages.${system}.plinth-project
          ];
          extraShellHook = ''
            echo "Project site: plinth-project serve --config website/plinth-project.toml"
            echo "Documentation: mdbook serve docs"
          '';
        };
      });

    templates.default = {
      path = ../example;
      description = "A dns-manager example flake";
      welcomeText = ''
        A dns-manager example: declare DNS data and render zonefiles / octoDNS / Cloudflare config.
      '';
    };
  };
}
