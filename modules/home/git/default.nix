{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.myModules.home.git;

  # Public halves of every host's signing key, written by
  # `git signing-key export`. Importing them everywhere lets any host verify
  # commits made on any other host.
  hostKeys =
    lib.mapAttrsToList (name: _: ./keys + "/${name}")
    (lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".asc" name) (builtins.readDir ./keys));
in {
  options.myModules.home.git = {
    enable = lib.mkEnableOption "git with signing and aliases";

    userName = lib.mkOption {
      type = lib.types.str;
      default = "Felix Berger";
      description = "Git user name";
    };

    userEmail = lib.mkOption {
      type = lib.types.str;
      default = "felix.enok.berger@gmail.com";
      description = "Git user email";
    };

    signingKey = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        GPG key fingerprint to sign with. When null, gpg picks this host's
        unrevoked key by committer email, which is what lets each host rotate
        its own key without a config change.
      '';
    };

    legacySshSigningKey = lib.mkOption {
      type = lib.types.str;
      default = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDHEA0GhkjkbuZGBnjtXSoQ9zpeXPCTTRYvfJX6RniI6";
      description = "Retired SSH signing key, kept so older commits still verify locally";
    };
  };

  config = lib.mkIf cfg.enable {
    # Available as `git signing-key`.
    home.packages = [
      (pkgs.callPackage ../../../packages/git-signing-key/package.nix {
        # Same gpg as gpg-agent and the managed keyring.
        gnupg = config.programs.gpg.package;
        git = config.programs.git.package;
      })
    ];

    programs.gpg = {
      enable = true;
      publicKeys =
        map (source: {
          inherit source;
          trust = 5;
        })
        hostKeys;
    };

    services.gpg-agent = {
      enable = true;
      pinentry.package =
        if pkgs.stdenv.hostPlatform.isDarwin
        then pkgs.pinentry_mac
        else pkgs.pinentry-curses;
    };

    programs.git = {
      enable = true;

      ignores = [
        ".DS_Store"
      ];

      settings = {
        user = {
          name = cfg.userName;
          email = cfg.userEmail;
        };

        github.user = "dumspy";
        push.autoSetupRemote = true;
        core.editor = "nvim";
        init.defaultBranch = "development";

        alias = {
          dlog = "-c diff.external=difft log --ext-diff";
          dshow = "-c diff.external=difft show --ext-diff";
          ddiff = "-c diff.external=difft diff";
        };
      };
      signing = {
        format = "openpgp";
        # Key UIDs carry the hostname ("Name (host) <email>"), so match on the
        # email alone; the default "Name <email>" lookup would find nothing.
        key =
          if cfg.signingKey != null
          then cfg.signingKey
          else "<${cfg.userEmail}>";
        # Also sets tag.gpgSign, so annotated tags are signed too.
        signByDefault = true;
        allowedSigners = "${cfg.userEmail} ${cfg.legacySshSigningKey}";
      };
    };
  };
}
