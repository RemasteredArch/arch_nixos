{
    lib,
    ...
}:

let
    acceptedKeyTypes = [ "ssh-mldsa44-ed25519" ];
    hosts."cache.remasteredarch.net" = {
        order = 100;
        User = "builder";
        KbdInteractiveAuthentication = false;
        IdentityFile = "/root/.ssh/id_builder@cache.remasteredarch.net";
        # Only use the specified identity, don't query the SSH agent.
        IdentitiesOnly = true;

        HostKeyAlgorithms = builtins.toString acceptedKeyTypes;
        PubkeyAcceptedAlgorithms = builtins.toString acceptedKeyTypes;
        CASignatureAlgorithms = builtins.toString acceptedKeyTypes;
        HostbasedAcceptedAlgorithms = builtins.toString acceptedKeyTypes;
    };

    # This is ported essentially verbatim from
    # <https://github.com/NixOS/nixpkgs/commit/ead0d2b8e41dc83ee8626f443e2dd94f31b16701>. Copyright
    # 2026 Doron Behar, distributed under the MIT license.
    #
    # This code is already present in NixOS 26.11, so this section will be removed when
    # `nixos-raspberrypi`'s update to NixOS 26.11 lands in `main`.
    sshConfigValue = v: if builtins.isBool v then lib.boolToYesNo v else toString v;
    hostSettingsText = lib.generators.toKeyValue {
        mkKeyValue = lib.generators.mkKeyValueDefault {
            mkValueString = sshConfigValue;
        } " ";
        indent = "  ";
    };
    hostsText = lib.pipe hosts [
        (lib.mapAttrsToList (
            pattern: hostCfg:
            # `order` is forced here so that it is required for a lone block too,
            # which `sort` would otherwise never compare against anything.
            lib.seq hostCfg.order {
                inherit pattern;
                inherit (hostCfg) order;
                settings = removeAttrs hostCfg [ "order" ];
            }
        ))
        # `ssh_config(5)` applies the first obtained value for each keyword, so the
        # blocks are written in ascending `order`, and sharing an `order` value is
        # an error rather than an arbitrary choice between the two blocks.
        (lib.sort (
            a: b:
            if a.order != b.order then
                a.order < b.order
            else
                throw "programs.ssh.hosts: blocks '${a.pattern}' and '${b.pattern}' cannot have the same order value (${toString a.order})"
        ))
        (map (host: "Host ${host.pattern}\n" + hostSettingsText host.settings))
        (lib.concatStringsSep "\n")
    ];
in
{
    nix = {
        buildMachines = [
            {
                # The SSH hostname.
                hostName = "cache.remasteredarch.net";
                systems = [
                    "x86_64-linux"
                    # Emulated.
                    "aarch64-linux"
                ];
                # SSH protocol custom to Nix that does something unspecified to avoid `trusted-users`.
                protocol = "ssh-ng";
                maxJobs = 8;
                # Approximately.
                speedFactor = 5;
                # Just a guess.
                supportedFeatures = [
                    # Can run NixOS tests.
                    "nixos-test"
                    # Can build huge packages, like the Linux Kernel and Chromium.
                    "big-parallel"
                    # Can build inside of a VM.
                    "kvm"
                ];
                mandatoryFeatures = [ ];
            }
        ];
        distributedBuilds = true;

        settings = {
            substituters = [ "ssh-ng://cache.remasteredarch.net" ];
            trusted-public-keys = [
                "cache.remasteredarch.net-1:IcFR6VpLqRwbxkHQqO/qMivGY6hi/Zu7o++qsxn5UhU="
            ];
        };
    };

    programs.ssh = {
        knownHosts."cache.remasteredarch.net".publicKey =
            (import ./public-keys.nix)."cache.remasteredarch.net";
    }
    // (
        if lib.versionOlder lib.version "26.11" then
            {
                # TO-DO: stop generating this text manually, just use `hosts` when NixOS 26.11 lands.
                extraConfig = hostsText;
            }
        else
            {
                inherit hosts;
            }
    );

}
