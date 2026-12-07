# git signing-key: manage this host's own GPG commit-signing key.
#
# The private key is generated locally, never leaves the machine and never
# enters the Nix store, so it can be revoked or rotated per host without
# touching any other system.

email="$(git config user.email)"
uid="$(git config user.name) ($(hostname -s)) <$email>"

# Fingerprint of this host's usable (not expired, revoked or disabled) key.
current_fpr() {
  { gpg --list-secret-keys --with-colons "$email" 2>/dev/null || true; } |
    awk -F: '$1 == "sec" && $2 !~ /[erd]/ { want = 1; next } want && $1 == "fpr" { print $10; want = 0 }' |
    tail -n1
}

require_fpr() {
  fpr="$(current_fpr)"
  [ -n "$fpr" ] || {
    echo "No usable signing key, run: git signing-key new" >&2
    exit 1
  }
}

case "${1:-status}" in
  new)
    # No passphrase and no expiry on purpose: agents must be able to sign
    # unattended. The key is host-local; revoke it to retire it.
    gpg --batch --yes --pinentry-mode loopback --passphrase "" \
      --quick-gen-key "$uid" ed25519 sign never
    require_fpr
    echo "Created $fpr for: $uid"
    echo "Add it to GitHub (Settings > SSH and GPG keys) from: git signing-key export"
    ;;
  export)
    require_fpr
    gpg --armor --export "$fpr"
    ;;
  revoke)
    # Leaked/compromised key: revoke it using the certificate gpg generated
    # alongside the key, then drop the now useless secret half so gpg's
    # lookup by email doesn't stop at it. The public half stays so older
    # commits still verify.
    require_fpr
    sed 's/^:-----BEGIN/-----BEGIN/' "$(gpgconf --list-dirs homedir)/openpgp-revocs.d/$fpr.rev" | gpg --import
    gpg --batch --yes --delete-secret-keys "$fpr"
    echo "Revoked $fpr. Delete key ${fpr: -16} from GitHub, then: git signing-key new"
    ;;
  status)
    gpg --list-secret-keys --keyid-format long "$email" 2>/dev/null || echo "No signing key yet, run: git signing-key new"
    ;;
  *)
    echo "usage: git signing-key [status|new|export|revoke]" >&2
    exit 1
    ;;
esac
