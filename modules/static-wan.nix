{ lib, config, ... }:

let
  cfg = config.networking.staticWan;
in
{
  options.networking.staticWan = {
    enable = lib.mkEnableOption "static /32 (on-link gateway) WAN via systemd-networkd";

    macAddress = lib.mkOption {
      type = lib.types.str;
      description = "MAC address of the WAN interface to match.";
    };

    addresses = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = "Static addresses with prefix, e.g. [ \"203.0.113.5/32\" \"2001:db8::2/64\" ].";
    };

    ipv4Gateway = lib.mkOption {
      type = lib.types.str;
      description = "IPv4 gateway, reached on-link (GatewayOnLink) since the address is a /32.";
    };

    ipv6Gateway = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "IPv6 gateway, or null to skip.";
    };

    nameservers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "1.1.1.1" "2606:4700:4700::1111" ];
      description = "Upstream resolvers for the host itself.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.useDHCP = false;
    networking.useNetworkd = true;
    networking.nameservers = cfg.nameservers;

    systemd.network.networks."10-wan" = {
      matchConfig.MACAddress = cfg.macAddress;
      address = cfg.addresses;
      routes =
        # Маршрут по умолчанию (IPv4)
        [ {
          Gateway = cfg.ipv4Gateway;
          Destination = "0.0.0.0/0";
          GatewayOnLink = true;
        } ]
        # Добавляем IPv6-маршрут по умолчанию, если указан шлюз
        ++ lib.optional (cfg.ipv6Gateway != null) {
          Gateway = cfg.ipv6Gateway;
          Destination = "::/0";
          GatewayOnLink = true;
        };
    };
  };
}
