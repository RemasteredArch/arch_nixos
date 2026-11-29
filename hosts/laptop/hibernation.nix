# Configures sleeping (suspending to memory) and hibernation (suspending to disk).
#
# Based off of <https://nixos.wiki/wiki/Hibernation>.
let
    # You would want `"suspend-then-hibernate"` for a functioning device.
    lidBehavior = "ignore";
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
    memorySleepMode = "s2idle";
in
{
    services.logind.settings.Login = {
        PowerKey = "hibernate";
        PowerKeyLongPress = "poweroff";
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
        SuspendState = "mem";

        MemorySleepMode = memorySleepMode;
    };
}
