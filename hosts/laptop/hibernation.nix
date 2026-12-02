# Configures sleeping (suspending to memory) and hibernation (suspending to disk).
#
# Based off of <https://nixos.wiki/wiki/Hibernation>.
{
    config,
    pkgs,
    lib,
    ...
}:

let
    # See <https://www.mankier.com/5/systemd-sleep.conf#Description>.
    systemdSleepModes = {
        suspend = "suspend";
        hibernate = "hibernate";
        hybridSleep = "hybrid-sleep";
        suspendThenHibernate = "suspend-then-hibernate";
    };
    # See <https://www.mankier.com/5/logind.conf#Options-HandlePowerKey>.
    systemdPowerActions = systemdSleepModes // {
        ignore = "ignore";
        poweroff = "poweroff";
        reboot = "reboot";
        halt = "halt";
        kexec = "kexec";
        sleep = "sleep";
        lock = "lock";
        factoryReset = "factory-reset";
        secureAttentionKey = "secure-attention-key";
    };
    # See the `/sys/power/mem_sleep` section of
    # <https://docs.kernel.org/admin-guide/pm/sleep-states.html#basic-sysfs-interfaces-for-system-suspend-and-hibernation>.
    kernelSleepModes = {
        suspendToIdle = "s2idle";
        standby = "shallow";
        suspendToRam = "deep";
    };
    # See the `/sys/power/state` section of
    # <https://docs.kernel.org/admin-guide/pm/sleep-states.html#basic-sysfs-interfaces-for-system-suspend-and-hibernation>.
    kernelPowerStates = {
        hibernation = "disk";
        suspendToIdle = "freeze";
        standby = "standby";
        # Defer to the defined sleep mode (`/sys/power/mem_sleep`), which may actually be one of the
        # above modes.
        memSleep = "mem";
    };
    gnomePowerKeyActions = {
        suspend = "suspend";
        interactivePowerOff = "interactive";
        hibernate = "hibernate";
        ignore = "nothing";
    };

    lidBehavior = systemdPowerActions.suspendThenHibernate;
    # Prefer to suspend-to-idle, a strictly software-based approach that avoids the commonly poor
    # support for S3 ("deep") sleep. The same state as Windows Modern Standby, though Linux doesn't
    # make use of the wake-on-network features that cause Windows Modern Standby's notorious issues.
    #
    # The alternative (on this machine) is `"deep"`, which actually suspends to RAM during memory
    # suspend instead of idling.
    #
    # See:
    #
    # - <https://wiki.archlinux.org/title/Power_management/Suspend_and_hibernate>
    # - <https://docs.kernel.org/admin-guide/pm/sleep-states.html#basic-sysfs-interfaces-for-system-suspend-and-hibernation>
    memorySleepMode = kernelSleepModes.suspendToIdle;
in
{
    services.logind.settings.Login = {
        # Does nothing when GNOME is running. When that occurs, the dconf setting
        # `/org/gnome/settings-daemon/plugins/power/power-button-action` controls this behavior
        # instead.
        PowerKey = systemdPowerActions.hibernate;
        PowerKeyLongPress = systemdPowerActions.poweroff;
        HandleLidSwitch = lidBehavior;
        # I don't think this does anything.
        LidSwitch = lidBehavior;
    };

    # Probably irrelevant if `MemorySleepMode` is configured in systemd.
    boot.kernelParams = [ "mem_sleep_default=${memorySleepMode}" ];
    # Define time delay for hibernation.
    #
    # See <https://www.mankier.com/5/systemd-sleep.conf#Options>.
    systemd.sleep.settings.Sleep = {
        # Hibernate after being asleep for sixty minutes (or after dipping below 5% battery).
        HibernateDelaySec = "60m";

        # Initially suspend to memory.
        SuspendState = kernelPowerStates.memSleep;

        # What, exactly, "suspending to memory" means.
        MemorySleepMode = memorySleepMode;
    };

    programs.dconf.profiles.user.databases = lib.mkIf config.services.laptop.gnome.enable [
        {
            lockAll = true;
            settings = {
                "org/gnome/settings-daemon/plugins/power" = {
                    power-button-action = gnomePowerKeyActions.hibernate;
                };
            };
        }
    ];

    # Work around the Wi-Fi card in the laptop not waking back up correctly after sleeping.
    systemd.services.wifi-resume = {
        enable = true;
        description = "Restart NetworkManager after resuming from suspend";
        after = [ "suspend.target" ];
        serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.networkmanager}/bin/nmcli radio wifi on";
        };
        wantedBy = [ "suspend.target" ];
    };
}
