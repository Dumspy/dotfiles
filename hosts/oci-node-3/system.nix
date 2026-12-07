{
  config,
  pkgs,
  lib,
  ...
}: {
  system.stateVersion = "26.05";
  imports = [
    ./hardware-configuration.nix
  ];

  # Boot options
  boot.loader.grub = {
    enable = true;
    device = "nodev";
    efiSupport = true;
    efiInstallAsRemovable = true;
  };
  boot.loader.efi.efiSysMountPoint = "/boot/efi";

  zramSwap.enable = true;

  # Modules
  myModules.system = {
    tailscale = {
      enable = true;
      exitNode = true;
    };
    openssh = {
      enable = true;
      authorizedKeys = [config.var.publicKey];
    };
    shell.default = "zsh";
    deploy.enable = true;
    k3s = {
      enable = true;
      role = "server";
      nodeIp = "10.0.1.215";
      flannelIface = "enp0s6";
      extraFlags = [
        "--tls-san=10.0.1.215"
        "--tls-san=100.64.54.67"
        "--node-label=role=database"
        "--disable=traefik"
        "--write-kubeconfig-mode 0644"
      ];
    };
  };

  # Workaround for https://github.com/NixOS/nix/issues/8502
  services.logrotate.checkConfig = false;

  # Networking
  networking.hostName = "oci-node-3";
  networking.domain = "nixossn.nixosvcn.oraclevcn.com";
  networking.useDHCP = lib.mkDefault true;

  # Time zone
  time.timeZone = "Europe/Copenhagen";

  # Locale
  i18n.defaultLocale = "en_DK.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "da_DK.UTF-8";
    LC_IDENTIFICATION = "da_DK.UTF-8";
    LC_MEASUREMENT = "da_DK.UTF-8";
    LC_MONETARY = "da_DK.UTF-8";
    LC_NAME = "da_DK.UTF-8";
    LC_NUMERIC = "da_DK.UTF-8";
    LC_PAPER = "da_DK.UTF-8";
    LC_TELEPHONE = "da_DK.UTF-8";
    LC_TIME = "da_DK.UTF-8";
  };

  # User
  users.users.nixos = {
    isNormalUser = true;
    description = "nixos";
    extraGroups = ["networkmanager" "wheel"];
    hashedPassword = "$y$j9T$8R.g9In3C6CZP1FVcRKoM.$5OcjxY6bfsihBD1mlRsirXvzIx0DZkBeQO74V5XCq96";
  };

  # Packages
  environment.systemPackages = [
    pkgs.git
    pkgs.htop
    pkgs.curl
    pkgs.k9s
    pkgs.gcc
    pkgs.gnumake
  ];

  environment.variables = {
    KUBECONFIG = "$HOME/.kube/config";
  };

  # Firewall (6443 and 8472 are opened by the k3s module)
  networking.firewall.allowedTCPPorts = [22 41641];
  networking.firewall.allowedUDPPorts = [41641];

  # Grow the root LV and its filesystem into any free space on the boot volume.
  # Root is XFS on LVM (ocivolume/root on the last partition), which
  # boot.growPartition and fileSystems."/".autoResize cannot handle.
  systemd.services.grow-root = {
    description = "Grow root PV, LV and filesystem to fill the boot volume";
    wantedBy = ["multi-user.target"];
    after = ["local-fs.target"];
    path = [pkgs.cloud-utils.guest pkgs.lvm2.bin pkgs.util-linux pkgs.xfsprogs];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      set -euo pipefail
      for pv in $(pvs --noheadings -o pv_name --select vg_name=ocivolume); do
        part=$(basename "$(readlink -f "$pv")")
        disk=$(lsblk -no PKNAME "/dev/$part")
        # growpart exits 1 when there is nothing to grow
        growpart "/dev/$disk" "$(cat "/sys/class/block/$part/partition")" || [ $? -eq 1 ]
        pvresize "$pv"
      done
      if [ "$(vgs --noheadings --units b --nosuffix -o vg_free ocivolume | tr -d ' ')" -gt 0 ]; then
        lvextend -l +100%FREE ocivolume/root
      fi
      xfs_growfs /
    '';
  };
}
