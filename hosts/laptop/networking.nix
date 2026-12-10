{
    config,
    lib,
    pkgs,
    inputs,
    ...
}:

let
    cfg = config.services.laptop.networking;
    allAddrs = import ../../common/addresses.nix { inherit lib; };
    addrs = allAddrs.laptop;
in
{
    options.services.laptop.networking = {
        enable = lib.mkEnableOption "Configures networking for `laptop`";
        configureUsbEthernet = lib.mkOption {
            type = lib.types.bool;
            description = ''
                Whether or not to configure the USB Ethernet dongle used for `laptop`,
                matched based on MAC address.
                This will cause ~100 seconds of delay during boot if the dongle is not plugged in.
            '';
            default = false;
        };
    };

    config = lib.mkIf cfg.enable {
        systemd.network = {
            # Filter out the USB Ethernet link when USB Ethernet shouldn't be configured.
            links = lib.attrsets.filterAttrs (
                k: v: cfg.configureUsbEthernet -> k.linkConfig.Name != addrs.usb-eth.name
            ) addrs.systemdLinks;
            networks."45-usb-ethernet" = lib.mkIf cfg.configureUsbEthernet {
                matchConfig.name = addrs.usb-eth.name;
                linkConfig.RequiredForOnline = "no";
            };
        };

        # Provides multicast DNS and DNS service discovery.
        services.avahi = {
            enable = true;
            # Opens UDP port 5353.
            openFirewall = true;
        };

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

        networking = {
            hostName = addrs.hostname;

            # IPv6 is a myth invented by big IANA to scare you into using DHCP!
            enableIPv6 = false;

            interfaces.usb-eth = lib.mkIf cfg.configureUsbEthernet {
                useDHCP = true;

                ipv4.addresses = [
                    {
                        address = addrs.usb-eth.ipv4;
                        prefixLength = allAddrs.network.subnetPrefixLen;
                    }
                ];
            };

            hosts = allAddrs.hostsFileEntries;

            # Note that many services open firewall ports on their own, so this is not an exhaustive
            # list.
            firewall = {
                enable = true;

                interfaces.usb-eth = lib.mkIf cfg.configureUsbEthernet {
                    allowedTCPPorts = [
                        22 # Used by OpenSSH.
                    ];
                };
            };
        };

        services.tailscale = {
            enable = true;
        };
    };
}
