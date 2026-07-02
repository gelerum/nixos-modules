{ lib, config, pkgs, ... }:

let
  cfg = config.services.realityProxy;

  mkBlocklist = { name, hash }:
    let
      src = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/${name}.txt";
        inherit hash;
      };
    in
    pkgs.runCommand "${name}.srs" { nativeBuildInputs = [ pkgs.sing-box pkgs.jq ]; } ''
      grep -vE '^[#!]|^[[:space:]]*$' ${src} \
        | jq -Rn '{version:3, rules:[{domain_suffix:[inputs]}]}' > rules.json
      sing-box rule-set compile --output $out rules.json
    '';

  compiled = lib.optionals cfg.blocking.enable
    (map (r: { inherit (r) name; path = mkBlocklist r; }) cfg.blocking.ruleSets);
in
{
  options.services.realityProxy = {
    enable = lib.mkEnableOption "VLESS-Reality-Vision proxy (sing-box)";

    port = lib.mkOption {
      type = lib.types.port;
      default = 443;
      description = "TCP port the VLESS inbound listens on.";
    };

    serverName = lib.mkOption {
      type = lib.types.str;
      example = "dl.google.com";
      description = "Camouflage host: TLS SNI and the Reality handshake target.";
    };

    destPort = lib.mkOption {
      type = lib.types.port;
      default = 443;
      description = "Port of the Reality handshake target.";
    };

    shortId = lib.mkOption {
      type = lib.types.str;
      description = "Reality short_id (even-length hex). Must match the client's sid.";
    };

    realityPrivateKeyFile = lib.mkOption {
      type = lib.types.str;
      description = "Path to a file holding the Reality x25519 private key (e.g. a sops secret path).";
    };

    users = lib.mkOption {
      description = "VLESS users; each uuidFile is a path to a file holding that user's UUID.";
      type = lib.types.listOf (lib.types.submodule {
        options = {
          name = lib.mkOption { type = lib.types.str; };
          uuidFile = lib.mkOption { type = lib.types.str; };
        };
      });
    };

    doh = {
      tag = lib.mkOption {
        type = lib.types.str;
        default = "cloudflare-doh";
      };
      server = lib.mkOption {
        type = lib.types.str;
        default = "1.1.1.1";
        description = "DoH resolver IP (must be an IP, so there is no bootstrap loop).";
      };
    };

    blocking = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Reject ad/tracker + malware/phishing domains for every user, server-side.";
      };
      ruleSets = lib.mkOption {
        description = "hagezi wildcard lists compiled to binary rule-sets at build time.";
        type = lib.types.listOf (lib.types.submodule {
          options = {
            name = lib.mkOption { type = lib.types.str; };
            hash = lib.mkOption { type = lib.types.str; };
          };
        });
        default = [
          { name = "pro-onlydomains";      hash = "sha256-6rWYTlDyHxYjCwr3fbp1NC+Q3TOcygadacaUVRzvawc="; }
          { name = "tif.mini-onlydomains"; hash = "sha256-iBCVVCur79UAsA+mzA2UJeevq1Lft/r/kAnUqYzRl/c="; }
        ];
      };
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.allowedTCPPorts = [ cfg.port ];

    services.sing-box = {
      enable = true;
      settings = {
        log.level = "warn";

        dns = {
          servers = [
            { type = "https"; tag = cfg.doh.tag; server = cfg.doh.server; }
          ];
          rules = lib.optional (compiled != [ ]) {
            rule_set = map (r: r.name) compiled;
            action = "reject";
          };
        };

        route = {
          rule_set = map (r: {
            type = "local";
            tag = r.name;
            format = "binary";
            path = "${r.path}";
          }) compiled;
          rules = [
            { action = "sniff"; }
            { protocol = "dns"; action = "hijack-dns"; }
          ];
        };

        inbounds = [{
          type = "vless";
          tag = "vless-in";
          listen = "::";
          listen_port = cfg.port;
          users = map (u: {
            name = u.name;
            uuid._secret = u.uuidFile;
            flow = "xtls-rprx-vision";
          }) cfg.users;
          tls = {
            enabled = true;
            server_name = cfg.serverName;
            reality = {
              enabled = true;
              handshake = {
                server = cfg.serverName;
                server_port = cfg.destPort;
              };
              private_key._secret = cfg.realityPrivateKeyFile;
              short_id = [ cfg.shortId ];
            };
          };
        }];

        outbounds = [
          { type = "direct"; tag = "direct"; }
        ];
      };
    };
  };
}
