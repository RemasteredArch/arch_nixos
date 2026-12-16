{
    lib,
}:
let
    # Most commonly used by `laptop`, but floats between any device that needs it.
    usb-eth = {
        name = "usb-eth";
        mac = "0c:37:96:77:8c:32";
    };

    shallowMerge = listOfAttrs: builtins.foldl' (acc: elem: acc // elem) { } listOfAttrs;
    generateSystemdLinks =
        physicalIfs:
        shallowMerge (
            lib.lists.imap0 (
                i:
                { name, mac, ... }:
                {
                    "${builtins.toString (10 + i)}-${
                        builtins.replaceStrings
                            [
                                "ob-"
                                "add-"
                                "eth"
                                "wlan"
                            ]
                            [
                                "on-board-"
                                "add-on-"
                                "ethernet"
                                "wifi"
                            ]
                            name
                    }" =
                        {
                            matchConfig.PermanentMACAddress = mac;
                            linkConfig.Name = name;
                        };
                }
            ) physicalIfs
        );

    router =
        let
            ob-eth = {
                name = "ob-eth";
                mac = "2c:cf:67:50:3d:bb";
            };
            add-eth = {
                name = "add-eth";
                mac = "00:e0:4c:00:11:53";
            };
            ob-wlan = {
                name = "ob-wlan";
                mac = "ea:25:82:be:7e:b3";
            };
            physicalIfs = [
                ob-eth
                add-eth
                usb-eth
                ob-wlan
            ];

            # Unique to `router` as a NAT router.
            internalIf = ob-eth // {
                ipv4 = "192.168.68.208";
            };
            externalIf = add-eth // {
                ipv4 = "192.168.68.209";
            };
        in
        {
            hostname = "arch-router";
            primaryEthernetIf = internalIf;
            systemdLinks = generateSystemdLinks physicalIfs;

            inherit
                physicalIfs

                ob-eth
                add-eth
                usb-eth
                ob-wlan

                internalIf
                externalIf
                ;
        };
    laptop =
        let
            ob-wlan = {
                name = "ob-wlan";
                mac = "a8:59:5f:f6:be:fe";
            };
            physicalIfs = [
                usb-eth
                ob-wlan
            ];
        in
        {
            hostname = "arch-laptop";
            primaryEthernetIf = usb-eth;
            systemdLinks = generateSystemdLinks physicalIfs;

            inherit
                physicalIfs

                usb-eth
                ob-wlan
                ;
        };
    pc =
        let
            ob-eth = {
                name = "ob-eth";
                mac = "74:56:3c:3a:19:06";
                ipv4 = "192.168.68.211";
            };
            ob-wlan = {
                name = "ob-wlan";
                mac = "14:13:33:8f:d0:cf";
            };
            physicalIfs = [
                ob-eth
                ob-wlan
            ];
        in
        {
            hostname = "arch-pc";
            primaryEthernetIf = ob-eth;
            systemdLinks = generateSystemdLinks physicalIfs;

            inherit
                physicalIfs

                ob-eth
                ob-wlan
                ;
        };
    server =
        let
            ob-eth = {
                name = "ob-eth";
                mac = "9c:6b:00:19:a3:a7";
                ipv4 = "192.168.68.212";
            };
            physicalIfs = [
                ob-eth
            ];
        in
        {
            hostname = "arch-server";
            extraHostnames = [ "cache.remasteredarch.net" ];
            primaryEthernetIf = ob-eth;
            systemdLinks = generateSystemdLinks physicalIfs;

            inherit
                physicalIfs

                ob-eth
                ;
        };

    hosts = [
        router
        laptop
        pc
        server
    ];
    hostsWithStaticIpv4 = builtins.filter (host: builtins.hasAttr "ipv4" host.primaryEthernetIf) hosts;
in
{
    inherit
        router
        laptop
        pc
        server
        ;

    network = {
        subnet = "192.168.68.0";
        subnetPrefixLen = 22;
        dhcpRange = {
            first = "192.168.68.2";
            last = "192.168.68.199";
        };
        fallbackDns = [
            "9.9.9.11"
            "1.1.1.2"
        ];
    };

    hostsFileEntries = shallowMerge (
        builtins.map (
            host@{ hostname, primaryEthernetIf, ... }:
            {
                ${primaryEthernetIf.ipv4} = [ hostname ] ++ host.extraHostnames or [ ];
            }
        ) hostsWithStaticIpv4
    );
    dnsmasqStaticAssignments = builtins.map (
        { hostname, primaryEthernetIf, ... }:
        "${primaryEthernetIf.mac},${hostname},${primaryEthernetIf.ipv4}"
    ) hostsWithStaticIpv4;
}
