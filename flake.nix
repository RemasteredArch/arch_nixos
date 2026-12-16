{
    description = "My NixOS configurations";

    inputs = {
        nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
        nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
        nixvim = {
            url = "github:nix-community/nixvim";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        home-manager = {
            url = "github:nix-community/home-manager";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        disko = {
            url = "github:nix-community/disko";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";
        nixpkgs-rpi.follows = "nixos-raspberrypi/nixpkgs";
        disko-rpi = {
            url = "github:nix-community/disko";
            inputs.nixpkgs.follows = "nixos-raspberrypi/nixpkgs";
        };
    };

    outputs =
        inputs@{
            self,
            nixpkgs,
            nixos-wsl,
            nixvim,
            home-manager,
            disko,

            nixos-raspberrypi,
            nixpkgs-rpi,
            disko-rpi,
        }:
        {
            formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt-tree.override {
                settings.formatter.nixfmt.options = [ "--indent=4" ];
            };

            nixosConfigurations.wsl = inputs.nixpkgs.lib.nixosSystem {
                system = "x86_64-linux";
                specialArgs = { inherit inputs; };
                modules = [
                    ./hosts/loaner-laptop/default.nix

                    nixos-wsl.nixosModules.default
                    {
                        wsl = {
                            enable = true;
                            defaultUser = "arch";
                            # Explicitly register Windows executable binfmt support to avoid
                            # systemd's support breaking it.
                            interop.register = true;
                        };
                    }
                ];
            };

            nixosConfigurations.laptop = inputs.nixpkgs.lib.nixosSystem {
                system = "x86_64-linux";
                specialArgs = { inherit inputs; };
                modules = [
                    ./hosts/laptop/vm.nix
                    ./hosts/laptop/configuration.nix
                ];
            };

            nixosConfigurations.server = inputs.nixpkgs.lib.nixosSystem {
                system = "x86_64-linux";
                specialArgs = { inherit inputs; };
                modules = [
                    ./hosts/server/default.nix
                ];
            };

            nixosConfigurations.router = nixos-raspberrypi.lib.nixosSystem {
                specialArgs = {
                    inherit nixos-raspberrypi;
                    nixpkgs = nixpkgs-rpi;
                    disko = disko-rpi;
                };
                modules = [
                    ./hosts/router/raspberry-pi.nix
                    ./hosts/router/disko.nix
                    ./hosts/router/networking.nix
                    ./common/use-remote-builder.nix
                    ./common/hosts/server/configuration.nix
                    { services.networking.dhcpServer = false; }
                ];
            };
        };
}
