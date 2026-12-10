{
    config,
    pkgs,
    lib,
    ...
}:

let
    cfg = config.services.networking;

    allAddrs = import ../../common/addresses.nix { inherit lib; };
    addrs = allAddrs.router;
    internalIfName = addrs.internalIf.name;
    internalIp = addrs.internalIf.ipv4;
    externalIfName = addrs.externalIf.name;
    externalIp = addrs.externalIf.ipv4;
in
{
    options.services.networking = {
        nat = lib.mkOption {
            type = lib.types.bool;
            description = ''
                Whether or not this device should actually act as a NAT router.
                Disabling this defeats the purpose of `router` being a router,
                reducing it to just being a device on the network.
            '';
            default = true;
        };
        dhcpServer = lib.mkOption {
            type = lib.types.bool;
            description =
                let
                    inherit (allAddrs.network.dhcpRange)
                        first
                        last
                        ;
                in
                ''
                    Whether this device should be the authoritative DHCP server on the internal
                    network. Allocates addresses ${first} through ${last}.

                    This does nothing if {option}`services.networking.nat` is false.
                '';
            default = cfg.nat;
        };
        dnsServer = lib.mkOption {
            type = lib.types.bool;
            description = ''
                Whether this device should be a DNS server on the internal network.
            '';
            default = true;
        };
        useLocalDnsServer = lib.mkOption {
            type = lib.types.bool;
            description = ''
                Whether this device should submit DNS queries to its own DNS server.
            '';
            default = cfg.dnsServer;
        };
        configureStaticIpForExternalInterface = lib.mkOption {
            type = lib.types.bool;
            description = ''
                Whether the interface considered external (`${externalIfName}`) is granted a static
                IP address (${externalIp}) in addition to its DHCP-granted address, or if it only
                gets the address from DHCP.
            '';
            default = false;
        };
        tailscale = {
            enable = lib.mkOption {
                type = lib.types.bool;
                description = ''
                    Whether to enable Tailscale.
                '';
                default = true;
            };
        };
    };

    config = {
        assertions = [
            {
                assertion = cfg.dhcpServer -> cfg.nat;
                message = "DHCP server functionality may only be enabled alongside NAT routing";
            }
            {
                assertion = cfg.useLocalDnsServer -> cfg.dnsServer;
                message = "Local queries can only be handled by the DNS server if it is enabled";
            }
        ];

        systemd.network.links = addrs.systemdLinks;

        # Provides multicast DNS and DNS service discovery. Requires UDP port 5353 to be open.
        services.avahi.enable = true;

        boot.kernel.sysctl = {
            "net.ipv4.conf.all.arp_filter" = true;
        };

        networking = {
            hostName = addrs.hostname;

            # IPv6 is a myth invented by big IANA to scare you into using DHCP!
            enableIPv6 = false;

            useDHCP = true;

            nameservers = if cfg.useLocalDnsServer then [ "127.0.0.1" ] else allAddrs.network.fallbackDns;
            resolvconf.useLocalResolver = cfg.useLocalDnsServer;

            interfaces.${addrs.externalIf.name} = {
                useDHCP = true;

                ipv4.addresses = lib.mkIf cfg.configureStaticIpForExternalInterface [
                    {
                        address = addrs.externalIf.ipv4;
                        prefixLength = allAddrs.network.subnetPrefixLen;
                    }
                ];

                wakeOnLan.enable = true;
            };

            interfaces.${internalIfName} = {
                useDHCP = false;

                ipv4.addresses = [
                    {
                        address = externalIp;
                        prefixLength = allAddrs.network.subnetPrefixLen;
                    }
                ];
            };

            hosts = allAddrs.hostsFileEntries;

            nat = {
                enable = cfg.nat;
                enableIPv6 = false;
                externalInterface = externalIfName;
                internalInterfaces = [ internalIfName ];
            };

            firewall =
                let
                    opt = lib.lists.optional;
                in
                {
                    enable = true;

                    trustedInterfaces = opt cfg.tailscale.enable config.services.tailscale.interfaceName;

                    # Block ports quietly opened by services in this configuration.
                    allowedTCPPorts = lib.mkForce [ ];
                    allowedUDPPorts = lib.mkForce [ ];

                    interfaces = {
                        # Don't allow anything but SSH to the external interface.
                        #
                        # Note that in my current application, this router isn't actually hooked up
                        # directly to the Internet. If this is actually hook up to the Internet, you
                        # should probably disable this too. Ideally, nothing gets exposed, any
                        # access you need should be done with Tailscale.
                        ${externalIfName}.allowedTCPPorts = [ 22 ];

                        # Open all sorts of things to the local network.
                        ${internalIfName} = {
                            allowedTCPPorts = [
                                22 # Used by OpenSSH.
                            ]
                            ++ opt cfg.dnsServer 53;
                            allowedUDPPorts = [
                                9 # Used for Wake on LAN.
                                5353 # Used by Avahi for mDNS/DNS-SD.
                            ]
                            ++ opt cfg.dhcpServer 67
                            ++ opt cfg.dnsServer 53
                            ++ opt cfg.tailscale.enable config.services.tailscale.port;
                        };
                    };
                };

            nftables = {
                enable = true;
                # Keep things declarative.
                flushRuleset = true;
            };
        };

        # Provides DHCP and DNS, if requested to do so.
        services.dnsmasq = {
            enable = cfg.dhcpServer || cfg.dnsServer;
            # Do (or do not) configure dnsmasq as this device's DNS server.
            resolveLocalQueries = cfg.useLocalDnsServer;
            # Every long-form CLI option of dnsmasq, without the proceeding `--`.
            settings = {
                # The network interface to serve on.
                interface = internalIfName;
                # Only serve on the specified network interface.
                bind-interfaces = true;

                # Act as the authoritative (i.e., only) DHCP server on the network.
                dhcp-authoritative = true;
                # Ranges of IP addresses to allocate. An empty list disables dnsmasq's DHCP server.
                dhcp-range =
                    let
                        inherit (allAddrs.network.dhcpRange)
                            first
                            last
                            ;
                    in
                    lib.lists.optionals cfg.dhcpServer [ "${first},${last}" ];
                # A full list of named options can be found with `dnsmasq --help dhcp`.
                dhcp-option = [
                    "option:router,${internalIp}"
                    "option:dns-server,${internalIp}"
                ];
                # Static assignments.
                dhcp-host = allAddrs.dnsmasqStaticAssignments;

                # Setting the port to 0 disables dnsmasq's DNS server.
                port = lib.mkIf (!cfg.dnsServer) 0;
                # Use the dnscrypt-proxy instance as the upstream, which will encrypt requests.
                server = [ "127.0.0.1#5354" ];
                # Only use the statically configured DNS servers, don't read from
                # `/etc/resolve.conf`.
                no-resolv = true;
                # Don't forward plain names to the upstream servers. I.e., do forward `nixos.org`,
                # but do not forward `nixos`.
                domain-needed = true;
                # Don't forward reverse lookups for IP addresses in private IP ranges
                # (192.168.0.0/16, 10.0.0.0/8, etc.)
                bogus-priv = true;

                dnssec = true;
                trust-anchor =
                    let
                        # Digests from the store, generated by `unbound-anchor`.
                        digests = builtins.readFile "${pkgs.dns-root-data}/root.ds";
                        # Split a string along newlines and filter out empty lines.
                        splitLines =
                            str: builtins.filter (f: builtins.stringLength f != 0) (lib.strings.splitString "\n" str);
                        # Split a string along spaces.
                        splitSpace = lib.strings.splitString " ";
                        # Zip together two lists into an attribute set, using elements from the
                        # first as the names for the corresponding values in the second.
                        #
                        # E.g., `nameValues [ "a", "b" ] [ 1, 2 ]` returns `{ a = 1; b = 2; }`.
                        nameValues =
                            names: values:
                            lib.attrsets.mergeAttrsList (
                                lib.lists.zipListsWith (name: val: {
                                    ${name} = val;
                                }) names values
                            );
                        # E.g., `. IN DS 20326 8 2 E06D44` becomes
                        # `{ zone = "."; resourceRecordType = "IN"; ...; digest = "E06D44" }`.
                        parseDigest =
                            line:
                            nameValues [
                                "zone"
                                "resourceRecordClass"
                                "resourceRecordType"
                                "keyTag"
                                "algorithm"
                                "digestType"
                                "digest"
                            ] (splitSpace line);
                        # Validate that the given digest is actually an Internet delegation signer
                        # resource record.
                        validateDigest =
                            digest:
                            assert lib.asserts.assertMsg (
                                digest.resourceRecordClass == "IN"
                            ) "expected only Internet resource records";
                            assert lib.asserts.assertMsg (
                                digest.resourceRecordType == "DS"
                            ) "expected only delegation signer resource records";
                            digest;
                        # Convert a digest from `parseLine` into a string appropriate for dnsmasq's
                        # `trust-anchor` option.
                        toTrustAnchorStr =
                            digest: "${digest.zone},${digest.keyTag},${digest.algorithm},${digest.digestType},${digest.digest}";
                    in
                    # For example:
                    #
                    # ```
                    # . IN DS 20326 8 2 E06D44B80B8F1D39A95C0B0D7C65D08458E880409BBC683457104237C7F8EC8D
                    # . IN DS 38696 8 2 683D2D0ACB8C9B712A1948B27F741219298D0A450D612C483AF444A4C0FB2B16
                    # ```
                    #
                    # Turns it into this:
                    #
                    # ```nix
                    # [
                    #     ".,20326,8,2,E06D44B80B8F1D39A95C0B0D7C65D08458E880409BBC683457104237C7F8EC8D"
                    #     ".,38696,8,2,683D2D0ACB8C9B712A1948B27F741219298D0A450D612C483AF444A4C0FB2B16"
                    # ]
                    # ```
                    map (line: toTrustAnchorStr (validateDigest (parseDigest line))) (splitLines digests);
            };
        };

        services.dnscrypt-proxy = {
            enable = cfg.dnsServer;
            settings = {
                # Use either Quad9 or Cloudflare DNS, whichever has lower latency.
                #
                # The Quad9 DNS is specifically their DNSCrypt-protected IPv4 DNS with malicious
                # domain filtering and ECS. ECS (EDNS Client-Subnet) is less private but provides
                # more optimal routing to CDNs.
                #
                # The Cloudflare DNS is also private (though I trust them less) and
                # malware-filtering (this I trust them on, though). As of writing, DNSCrypt is
                # connecting to it using DNS over HTTP (DoH).
                server_names = [
                    "quad9-dnscrypt-ip4-filter-ecs-pri"
                    "cloudflare-security"
                ];

                # Traditional DNS providers used to fetch the list of encrypted providers.
                bootstrap_resolvers = map (addr: "${addr}:53") allAddrs.network.fallbackDns;
                # Don't actually make request for IPv6 records.
                block_ipv6 = true;
                # Only use providers that support DNSSEC.
                require_dnssec = true;

                # Listen privately and on an unusual port --- it's dnsmasq's responsibility to
                # handle queries, dnscrypt-proxy just encrypts queries headed upstream.
                listen_addresses = [ "127.0.0.1:5354" ];
            };
        };

        # Don't wait for network connectivity to finish booting.
        systemd.network.wait-online.enable = false;
        boot.initrd.systemd.network.wait-online.enable = false;

        services.tailscale = lib.mkIf cfg.tailscale.enable {
            enable = true;
        };

        # Make Tailscale natively use nftables instead of iptables.
        #
        # This environment variable method is temporary:
        # <https://tailscale.com/docs/features/firewall-mode>.
        systemd.services.tailscaled.serviceConfig.Environment = lib.mkIf cfg.tailscale.enable [
            "TS_DEBUG_FIREWALL_MODE=nftables"
        ];
    };
}
