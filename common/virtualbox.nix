{
    pkgs,
    vbox-users,
    ...
}:
{
    virtualisation.virtualbox.host.enable = true;
    users.extraGroups.vboxusers.members = vbox-users;
}
