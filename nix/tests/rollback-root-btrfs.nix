{
  pkgs,
  inputs,
}:
inputs.disko.lib.testLib.makeDiskoTest {
  inherit pkgs;
  name = "rollback-root-btrfs";
  disko-config = import ../../systems/edge-nodes/disko-ovh.nix;
  efi = false;
  extraSystemConfig.imports = [../../systems/edge-nodes/modules/rollback-root.nix];
  extraTestScript = ''
    machine.succeed("touch /root-canary /persist/persist-canary")
    machine.shutdown()

    machine.start()
    machine.wait_for_unit("local-fs.target")
    machine.fail("test -e /root-canary")
    machine.succeed("test -e /persist/persist-canary")
    machine.succeed("journalctl -q -b UNIT=rollback-root.service JOB_TYPE=start JOB_RESULT=done | grep .")
    machine.fail("journalctl -q -b -u rollback-root.service | grep -F 'rollback-root:'")
  '';
}
