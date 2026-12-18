{ config, pkgs, lib, ... }:

let
  postgresUsers = [ "lars" "quassel" ];

  spire = "zh6185@zh6185.rsync.net";

  common-borg-options = {
    encryption.mode = "repokey";
    encryption.passCommand = "cat /etc/borg_passphrase";
    environment.BORG_REMOTE_PATH = "borg1";
    environment.BORG_RSH = "ssh -i /root/.ssh/id_borg";
    prune.keep.monthly = -1;
    prune.keep.within = "7d";
    repo = "${spire}:borg";
  };

  simple-nixos-mailserver = builtins.fetchTarball {
    url =
      "https://gitlab.com/simple-nixos-mailserver/nixos-mailserver/-/archive/8c298cd0d6885afa04864415143ffd421d069e07/nixos-mailserver-8c298cd0d6885afa04864415143ffd421d069e07.tar.gz";
    sha256 = "sha256-xglR47pRp9R/ormRR/oD46R1bPB1539GIGq5S1B/ny8=";
  };

in {
  imports = [
    ./common.nix
    ./ejabberd.nix
    <nixpkgs/nixos/modules/profiles/qemu-guest.nix>
    simple-nixos-mailserver
  ];

  boot.initrd.availableKernelModules =
    [ "ata_piix" "uhci_hcd" "virtio_pci" "sd_mod" "sr_mod" ];

  boot.loader.grub.device = "/dev/sda";

  fileSystems."/" = {
    device = "/dev/disk/by-uuid/5d9aee32-4ea7-4d3c-92c4-f8497b71113d";
    fsType = "ext4";
  };

  # Unfortunately, scripted networking can't use DHCP only for IPv4.
  networking.useDHCP = false;
  services.resolved.enable = false;
  systemd.network.enable = true;
  systemd.network.networks."40-hetzner" = {
    matchConfig.Name = "ens3";
    DHCP = "ipv4";
    address = [ "2a01:4f8:c2c:a8cd::1/64" ];
    gateway = [ "fe80::1" ];
  };

  documentation.nixos.enable = false;

  security.acme.certs."relto.u16.nl" = {
    extraDomainNames = [ "imap.u16.nl" "mail.u16.nl" "smtp.u16.nl" ];
    webroot = "/var/lib/acme/acme-challenge";
  };

  mailserver = {
    x509.useACMEHost = config.mailserver.fqdn;
    enable = true;
    fqdn = "relto.u16.nl";
    domains = [ "u16.nl" ];
    accounts."lars@u16.nl" = {
      hashedPassword =
        "$2y$05$KEryliesLyehI7i2dJudNOfYuX3UjUkrxv5WaDd96Q8XFAbwMqQHC";
      catchAll = [ "u16.nl" ]; # Receive from all addresses
      aliases = [ "@u16.nl" ]; # Send from all addresses
    };
    fullTextSearch = {
      enable = true;
      filters = [ "normalizer-icu" "snowball" ];
      languages = [ "en" "nl" ];
    };
    stateVersion = 3;
  };

  networking.firewall = {
    interfaces.ens3.allowedTCPPorts = lib.mkForce [
      22 # ssh
      25 # smtp
      80 # http
      443 # https
      465 # smtp tls
      587 # smtp starttls
      993 # imap tls
      4242 # quassel
      5222 # ejabberd c2s
      5269 # ejabberd s2s
      6697 # soju
    ];

    interfaces.ens3.allowedTCPPortRanges = lib.mkForce [ ];
    interfaces.ens3.allowedUDPPorts = lib.mkForce [
      30567 # wireguard
    ];

    interfaces.ens3.allowedUDPPortRanges = lib.mkForce [ ];
    interfaces.larsnet.allowedTCPPorts = lib.mkForce [
      4242 # quassel
      5222 # ejabberd c2s
      5432 # postgresql
    ];

    logRefusedConnections = false;
  };

  networking.hostName = "relto";

  networking.nat.enable = true;
  networking.nat.externalInterface = "ens3";
  networking.nat.internalInterfaces = [ "larsnet" ];

  networking.wireguard = {
    enable = true;
    interfaces.larsnet = {
      generatePrivateKeyFile = true;
      ips = [ "172.27.0.1/16" ];
      listenPort = 30567;
      privateKeyFile = "/etc/wireguard/larsnet.secret";
      postSetup = "ip link set mtu 1360 dev larsnet";
      peers = lib.attrValues {
        nokia6.allowedIPs = [ "172.27.0.2" ];
        nokia6.publicKey = "LQI1iPdhSk5QxrTsL+2ZLRICz9wD4qIJZjrfc7w4NkE=";
        pixel8a.allowedIPs = [ "172.27.0.3" ];
        pixel8a.publicKey = "cK6COw9ougqbIdhWud8zbGXUKILUjTw71yID/Tc1cUA=";
        amateria.allowedIPs = [ "172.27.0.4" ];
        amateria.publicKey = "lmL6nSdE3eP3R7KwHi7N4+Iaj2k6Qh9rNWigxYgD8CI=";
        edanna.allowedIPs = [ "172.27.0.5" ];
        edanna.publicKey = "kzlM5gXXaI9sl2TTnb14OY+qmFDc4aP89V/ITzcGhj4=";
        narayan.allowedIPs = [ "172.27.0.6" ];
        narayan.publicKey = "Nd/H8vMQ/9kB31xWJncZwKmOejLb8qTNbkubhA2N4VA=";
        serenia.allowedIPs = [ "172.27.0.7" ];
        serenia.publicKey = "fgBpOMnDYUeglDXW4Ww7C4/dHoGVCQdf1IsP5yCqE1c=";
      };
    };
  };

  nix.gc.automatic = true;
  nix.gc.options = "--delete-older-than 180d";
  nix.settings.cores = 2;
  nix.settings.max-jobs = 2;

  nixpkgs.config.allowUnfree = true;
  nixpkgs.localSystem = lib.systems.examples.gnu64;

  security.acme.acceptTerms = true;
  security.acme.defaults.email = "acme@u16.nl";

  services.borgbackup.jobs = {
    quassel = common-borg-options // {
      paths = "/tmp/quassel.psql";
      startAt = "*-*-* 05:00:00";
      preHook = ''
        /run/wrappers/bin/sudo -u quassel \
          ${config.services.postgresql.package}/bin/pg_dump > /tmp/quassel.psql
      '';
    };

    mail = common-borg-options // {
      paths = "/var/vmail";
      startAt = "*-*-* 04:00:00";
    };

    calendar = common-borg-options // {
      paths = "/tmp/radicale";
      startAt = "*-*-* 04:10:00";
      preHook = ''
        ${pkgs.util-linux}/bin/flock --shared /var/lib/radicale/collections/.Radicale.lock \
          cp -r /var/lib/radicale/collections/collection-root /tmp/radicale
      '';
    };
  };

  services.nginx = {
    enable = true;
    virtualHosts."calendar.u16.nl" = {
      enableACME = true;
      forceSSL = true;
      locations."/".proxyPass = "http://127.0.0.1:5232/";
    };
    virtualHosts."acme-challenge.u16.nl" = {
      serverAliases = [ "*.u16.nl" ];
      locations."/.well-known/acme-challenge".root =
        "/var/lib/acme/acme-challenge";
      locations."/".return = "301 https://$host$request_uri";
    };
  };

  services.postgresql = {
    enable = true;
    settings.listen_addresses = lib.mkForce "localhost,172.27.0.1";
    package = pkgs.postgresql_16;
    ensureDatabases = postgresUsers;
    ensureUsers = map (name: {
      inherit name;
      ensureDBOwnership = true;
    }) postgresUsers;
    authentication = ''
      host lars,u16 lars 172.27.0.2/32 trust
    '';
  };

  services.quassel = {
    certificateFile = "/var/lib/quassel/quasselCert.pem";
    dataDir = "/var/lib/quassel";
    enable = true;
    interfaces = [ "0.0.0.0" "::" ];
    requireSSL = true;
  };

  services.radicale = {
    enable = true;
    package = pkgs.radicale;
    settings = {
      server.hosts = [ "127.0.0.1:5232" ];
      # htpasswd -B -c /var/lib/radicale/htpasswd $username
      auth.type = "htpasswd";
      auth.htpasswd_filename = "/var/lib/radicale/htpasswd";
      auth.htpasswd_encryption = "bcrypt";
      storage.filesystem_folder = "/var/lib/radicale/collections";
    };
  };

  security.acme.certs.${config.services.soju.hostName} = {
    reloadServices = [ "soju" ];
    webroot = "/var/lib/acme/acme-challenge";
  };
  systemd.services.soju.requires =
    [ "acme-${config.services.soju.hostName}.service" ];
  systemd.services.soju.after =
    [ "acme-${config.services.soju.hostName}.service" ];
  systemd.services.soju.serviceConfig.RefreshOnReload = true;
  systemd.services.soju.serviceConfig.LoadCredential = [
    "fullchain.pem:${
      config.security.acme.certs.${config.services.soju.hostName}.directory
    }/fullchain.pem"
    "key.pem:${
      config.security.acme.certs.${config.services.soju.hostName}.directory
    }/key.pem"
  ];
  services.soju = {
    enable = true;
    hostName = "soju.u16.nl";
    tlsCertificate = "/run/credentials/soju.service/fullchain.pem";
    tlsCertificateKey = "/run/credentials/soju.service/key.pem";
  };

  services.unbound = {
    enable = true;
    settings.server.interface = [ "127.0.0.1" "::1" "172.27.0.1" ];
    settings.server.access-control = [
      "127.0.0.0/8 allow"
      "172.27.0.0/16 allow"
      "::1/128 allow"
    ];
  };

  systemd.services.postgresql.after = [ "wireguard-larsnet.service" ];

  system.stateVersion = "19.03"; # DO NOT CHANGE
}
