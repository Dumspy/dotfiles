# git signing-key: manage this host's own GPG commit-signing key.
#
# The private key is generated locally, never leaves the machine and never
# enters the Nix store, so it can be revoked or rotated per host without
# touching any other system.

email="$(git config user.email)"
uid="$(git config user.name) ($(hostname -s)) <$email>"

current_fpr() {
  gpg --list-secret-keys --with-colons "$email" 2>/dev/null |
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
    echo "Next: git signing-key upload, then git signing-key export from the dotfiles repo."
    ;;
  upload)
    # Needs the admin:gpg_key scope: gh auth refresh -s admin:gpg_key
    require_fpr
    gpg --armor --export "$fpr" | gh gpg-key add --title "$(hostname -s) $(date +%Y-%m-%d)" -
    ;;
  export)
    # Writes the public key (or its revocation) into the dotfiles repo so
    # every host can verify this host's commits locally. Run from the
    # dotfiles checkout, then commit and rebuild.
    fpr="${2:-}"
    [ -n "$fpr" ] || require_fpr
    keys_dir="$(git rev-parse --show-toplevel)/modules/home/git/keys"
    [ -d "$keys_dir" ] || {
      echo "Run this from the dotfiles checkout." >&2
      exit 1
    }
    file="$keys_dir/$(hostname -s)-${fpr: -16}.asc"
    gpg --armor --export "$fpr" >"$file"
    echo "Wrote $file; commit it and rebuild."
    ;;
  revoke)
    # Leaked/compromised key: remove it from GitHub so new forgeries don't
    # verify, then revoke it locally using the certificate gpg generated
    # alongside the key. Run `export` afterwards to publish the revocation.
    require_fpr
    gh gpg-key delete "${fpr: -16}" --yes || echo "Could not remove the key from GitHub, delete it by hand." >&2
    sed 's/^:-----BEGIN/-----BEGIN/' "$(gpgconf --list-dirs homedir)/openpgp-revocs.d/$fpr.rev" | gpg --import
    # Drop the now useless secret half so gpg's lookup by email doesn't stop
    # at the revoked key; the public half stays to verify older commits.
    gpg --batch --yes --delete-secret-keys "$fpr"
    echo "Revoked $fpr. Publish the revocation with: git signing-key export $fpr"
    ;;
  status)
    gpg --list-secret-keys --keyid-format long "$email" || echo "No signing key yet, run: git signing-key new"
    ;;
  *)
    echo "usage: git signing-key [status|new|upload|export [fingerprint]|revoke]" >&2
    exit 1
    ;;
esac
