{ ... }:

{
  # Second NVMe (Slot 2): the first 500G is left unallocated for a
  # Windows install; disko manages only the LUKS+LVM data partition
  # behind it. Never re-run disko in destroy/format mode on this disk
  # once Windows is installed: the Windows partitions are not in this
  # definition and would be removed.
  disko.devices = {
    disk.kingston = {
      device = "/dev/disk/by-path/pci-0000:c4:00.0-nvme-1";
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          data = {
            start = "501G";
            size = "100%";
            content = {
              type = "luks";
              name = "cryptkingston";
              # Unlocked via boot.initrd.luks.devices.cryptkingston in
              # default.nix using the LUKS UUID and TPM2 auto-unlock.
              initrdUnlock = false;
              content = {
                type = "lvm_pv";
                vg = "vg_kingston";
              };
            };
          };
        };
      };
    };

    lvm_vg.vg_kingston = {
      type = "lvm_vg";
      lvs = {
        data = {
          size = "500G";
          content = {
            type = "filesystem";
            format = "btrfs";
            mountpoint = "/mnt/disk2";
            mountOptions = [
              "compress=zstd"
              "noatime"
              "nofail"
            ];
          };
        };
      };
    };
  };
}
