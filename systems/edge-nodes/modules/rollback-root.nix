# Empties the root subvolume on every boot, between the root device appearing
# and its mount, so / holds only what /persist and the store bring back.
# Failures are logged rather than failing the unit: a missed rollback costs
# one boot with a stale /, while a failed initrd unit leaves a remote host at
# an emergency shell nobody can reach.
{
  config,
  pkgs,
  utils,
  ...
}: let
  rootDevice = config.fileSystems."/".device;
  rootDeviceUnit = "${utils.escapeSystemdPath rootDevice}.device";
  btrfs = "${pkgs.btrfs-progs}/bin/btrfs";
in {
  fileSystems."/persist".neededForBoot = true;

  boot.initrd.systemd.services.rollback-root = {
    description = "Empty the root subvolume";
    wantedBy = ["initrd.target"];
    # The partition appears only once udev has loaded the disk's driver, and
    # until the btrfs module is loaded mount falls back to a FUSE helper.
    requires = [rootDeviceUnit];
    after = ["systemd-modules-load.service" rootDeviceUnit];
    before = ["sysroot.mount"];
    unitConfig.DefaultDependencies = "no";
    serviceConfig.Type = "oneshot";
    script = ''
      mkdir -p /btrfs
      if ! mount -t btrfs -o subvolid=5 ${rootDevice} /btrfs; then
        echo "rollback-root: cannot mount ${rootDevice}; this boot keeps the previous /"
        exit 0
      fi
      if ${btrfs} subvolume delete -R /btrfs/root; then
        ${btrfs} subvolume create /btrfs/root || echo "rollback-root: cannot create the root subvolume"
      else
        echo "rollback-root: rollback failed; this boot keeps the previous /"
      fi
      umount /btrfs
    '';
  };
}
