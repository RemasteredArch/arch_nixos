{
    config,
    lib,
    pkgs,
    ...
}:

{
    imports = [
        ./hardware-configuration.nix
        ./networking.nix
        ../../common/neovim-minimal.nix
        ../../common/hosts/server/configuration.nix
    ];

    boot.loader = {
        systemd-boot.enable = true;
        efi.canTouchEfiVariables = true;
        grub.device = "/dev/nvme0n1";
    };

    fileSystems."/mnt/a" = {
        device = "/dev/disk/by-uuid/dccb31af-23f7-4438-9d44-42cd0f1cd144";
        fsType = "ext4";
    };

    fileSystems."/mnt/b" = {
        device = "/dev/disk/by-uuid/7e710081-95b4-4e76-a5e1-ada5f3119059";
        fsType = "ext4";
    };

    boot.binfmt = {
        # Prefer to statically load the emulators into the Kernel to support Docker.
        preferStaticEmulators = true;
        # Install emulators (mostly QEMU) for the specified architectures.
        emulatedSystems = [
            "aarch64-linux" # AKA `arm64`.
        ];
    };

    users.users.builder = {
        group = "builder";
        isSystemUser = true;
        createHome = false;
        openssh.authorizedKeys.keys = [
            (import ../../common/public-keys.nix)."builder@cache.remasteredarch.net"
        ];
        shell = pkgs.bashInteractive;
    };
    users.groups.builder = { };
    services.openssh.settings.AllowUsers = [ "builder" ];

    nix.settings = {
        secret-key-files = [ "/root/cache.remasteredarch.net-1.priv.pem" ];

        substituters = [ "https://nixos-raspberrypi.cachix.org" ];
        trusted-public-keys = [
            "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
        ];
    };

    virtualisation.docker.enable = true;
}
