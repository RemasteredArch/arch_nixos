{
    config,
    lib,
    pkgs,
    ...
}:

let
    cfg = config.services.laptop.networking;
    allAddrs = import ../../common/addresses.nix { inherit lib; };
    addrs = allAddrs.server;
in
{
    systemd.network.links = addrs.systemdLinks;

    # Provides multicast DNS and DNS service discovery. Requires UDP port 5353 to be open.
    services.avahi.enable = true;

    networking = {
        hostName = addrs.hostname;

        firewall = {
            enable = true;
            allowedTCPPorts = [
                22 # Used by OpenSSH.
            ];
            allowedUDPPorts = [
                9 # Used for Wake on LAN.
                5353 # Used by Avahi for mDNS/DNS-SD.
            ];
        };

        # IPv6 is a myth invented by big IANA to scare you into using DHCP!
        enableIPv6 = false;
        useDHCP = false;

        interfaces.ob-eth = {
            ipv4.addresses = [
                {
                    address = addrs.ob-eth.ipv4;
                    prefixLength = allAddrs.network.subnetPrefixLen;
                }
            ];

            wakeOnLan.enable = true;
        };

        nameservers = [
            "75.75.75.75"
            "76.76.76.76"
        ];

        defaultGateway = {
            address = "192.168.68.1";
            interface = "ob-eth";
        };

        hosts = allAddrs.hostsFileEntries;
    };
}
