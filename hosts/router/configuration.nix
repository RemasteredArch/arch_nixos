{
    pkgs,
    ...
}:

{
    imports = [
        ./networking.nix
    ];

    # Don't forget to set a password!
    users.users.arch = {
        initialPassword = "callslikecalls";
        isNormalUser = true;
        extraGroups = [
            "wheel"
        ];
        packages = with pkgs; [
            bat
            btop
            curl
            dig
            ethtool
            eza
            git
            htop
            iperf
            jq
            net-tools
            pciutils
            ripgrep
            tealdeer
            tmux
            unzip
            wget
            zip
        ];
        openssh.authorizedKeys.keys = [
            # `arch@remasteredarch.net`
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKP5f8jfyl79+ta53BkUTZoMHxI8H0Dh+jsMW4lqp0BH"
        ];
    };

    nix.settings.experimental-features = [
        "nix-command"
        "flakes"
    ];

    time.timeZone = "America/Los_Angeles";

    i18n.defaultLocale = "en_US.UTF-8";
    services.xserver.xkb.layout = "us";

    environment.systemPackages = with pkgs; [
        vim
        neovim
    ];

    services.openssh = {
        enable = true;
        settings = {
            PermitRootLogin = "no";
            AllowUsers = [ "arch" ];
            PasswordAuthentication = false;
        };
        # Only trust SSH keys explicitly added by this configuration, not those found in
        # `~/.ssh/authorized_keys`.
        authorizedKeysInHomedir = false;
    };

    services.fail2ban = {
        enable = true;
        ignoreIP = [ "arch-pc" ];
    };

    system.stateVersion = "25.11";
}
