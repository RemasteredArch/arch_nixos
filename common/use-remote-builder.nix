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
                system = "x86_64-linux";
                # SSH protocol custom to Nix that does something unspecified to avoid `trusted-users`.
                protocol = "ssh-ng";
                maxJobs = 3;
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
            extra-substituters = [ "ssh-ng://cache.remasteredarch.net" ];
            extra-trusted-public-keys = [
                "cache.remasteredarch.net-1:IcFR6VpLqRwbxkHQqO/qMivGY6hi/Zu7o++qsxn5UhU="
            ];
        };
    };

    programs.ssh = {
        hosts."cache.remasteredarch.net" = {
            order = 100;
            User = "builder";
            KbdInteractiveAuthentication = false;
            IdentityFile = "/root/.ssh/id_builder@cache.remasteredarch.net";
            # Only use the specified identity, don't query the SSH agent.
            IdentitiesOnly = true;

            HostKeyAlgorithms = [ "ssh-mldsa44-ed25519" ];
            PubkeyAcceptedAlgorithms = [ "ssh-mldsa44-ed25519" ];
            CASignatureAlgorithms = [ "ssh-mldsa44-ed25519" ];
            HostbasedAcceptedAlgorithms = [ "ssh-mldsa44-ed25519" ];
        };

        knownHosts."cache.remasteredarch.net".publicKey =
            (import ../../common/public-keys.nix)."cache.remasteredarch.net";
    };
}
