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

    users.users.builder = {
        isSystemUser = true;
        createHome = true;
        openssh.authorizedKeys.keys = [
            (import ../../common/public-keys.nix)."builder@cache.remasteredarch.net"
        ];
    };

    nix.settings.secret-key-files = [ "/root/cache.remasteredarch.net-1.priv.pem" ];

    virtualisation.docker.enable = true;
}
