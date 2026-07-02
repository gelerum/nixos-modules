{
  description = "Reusable NixOS modules";

  # No inputs: these are pure NixOS modules. `pkgs`/`lib`/`config` come from the
  # system that imports them.
  outputs = { self }: {
    nixosModules = {
      reality-proxy = ./modules/reality-proxy.nix;
      server-base = ./modules/server-base.nix;
      static-wan = ./modules/static-wan.nix;

      default = {
        imports = [
          ./modules/reality-proxy.nix
          ./modules/server-base.nix
          ./modules/static-wan.nix
        ];
      };
    };
  };
}
