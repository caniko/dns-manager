# Reusable Nix flake-check helpers for DDNS/octoDNS exclude invariants.
#
# Consumers pass their own host/zone DDNS declarations and octoDNS zone
# exclude lists without duplicating record normalization, issue formatting, or
# check derivation boilerplate.
{
  lib,
  checkDdnsExclusions,
}: rec {
  collectDdnsRecords = {
    ddnsRecords ? [],
    ip4Domains ? [],
    ip6Domains ? [],
    ddnsHosts ? [],
  }:
    ddnsRecords
    ++ map (fqdn: {
      inherit fqdn;
      type = "A";
    })
    ip4Domains
    ++ map (fqdn: {
      inherit fqdn;
      type = "AAAA";
    })
    ip6Domains
    ++ lib.concatMap (host: let
      families = host.families or ["ipv4" "ipv6"];
    in
      lib.optional (builtins.elem "ipv4" families) {
        inherit (host) fqdn;
        type = "A";
      }
      ++ lib.optional (builtins.elem "ipv6" families) {
        inherit (host) fqdn;
        type = "AAAA";
      })
    ddnsHosts;

  formatDdnsExclusionIssue = e: "  ${e.fqdn} (${
    if e.zone == null
    then "?"
    else e.zone
  } / ${e.type}): ${e.reason}";

  normalizeZones = lib.mapAttrs (_: zone: {
    excludeRecords =
      zone.excludeRecords or zone.exclude or [];
  });

  mkDdnsExclusionChecks = {
    pkgs,
    zones ? {},
    ddnsRecords ? [],
    ip4Domains ? [],
    ip6Domains ? [],
    ddnsHosts ? [],
    checkPrefix ? "dns",
  }: let
    allDdnsRecords = collectDdnsRecords {
      inherit ddnsRecords ip4Domains ip6Domains ddnsHosts;
    };
    inherit
      (checkDdnsExclusions {
        ddnsRecords = allDdnsRecords;
        zones = normalizeZones zones;
      })
      missingExcludes
      orphanExcludes
      ;
    coveredName = "${checkPrefix}-ddns-covered-by-excludes";
    orphanName = "${checkPrefix}-excludes-trace-to-ddns";
  in {
    "${coveredName}" = pkgs.runCommand coveredName {} (
      if missingExcludes == []
      then "touch $out"
      else ''
        echo "DDNS-managed addresses are missing matching zone excludes — octoDNS would try to delete them on next apply:" >&2
        ${lib.concatMapStrings (e: "echo ${lib.escapeShellArg (formatDdnsExclusionIssue e)} >&2\n") missingExcludes}
        exit 1
      ''
    );

    "${orphanName}" = pkgs.runCommand orphanName {} (
      if orphanExcludes == []
      then "touch $out"
      else ''
        echo "Zone A/AAAA excludes have no matching DDNS-managed FQDN — exclude added without a dynamic source:" >&2
        ${lib.concatMapStrings (e: "echo ${lib.escapeShellArg (formatDdnsExclusionIssue e)} >&2\n") orphanExcludes}
        exit 1
      ''
    );
  };
}
