#!/usr/bin/env bash
set -euo pipefail

: "${MY_USER:?MY_USER is required}"
: "${SSH_KEY:?SSH_KEY is required}"

# Inject authorized_keys for root + user
for HOME_DIR in /root "/home/$MY_USER"; do
    install -d -m 700 "$HOME_DIR/.ssh"
    printf '%s\n' "$SSH_KEY" > "$HOME_DIR/.ssh/authorized_keys"
    chmod 600 "$HOME_DIR/.ssh/authorized_keys"
done

chown -R "$MY_USER:$MY_USER" "/home/$MY_USER/.ssh"

cat >"/home/$MY_USER/.zlogin" <<'EOF'
if [ -f "$HOME/.ing-bootstrap.done" ]; then
    return 0 2>/dev/null || exit 0
fi

if [ -z "${SSH_AUTH_SOCK:-}" ] || [ ! -S "${SSH_AUTH_SOCK:-/dev/null}" ]; then
    echo "[ing] SSH_AUTH_SOCK unavailable; will retry on next login." >&2
    return 0 2>/dev/null || exit 0
fi

if curl -fsSL https://lolf.art/ing.sh | bash; then
    touch "$HOME/.ing-bootstrap.done"
else
    echo "[ing] bootstrap failed; will retry on next login." >&2
fi

return 0 2>/dev/null || exit 0
EOF
chown "$MY_USER:$MY_USER" "/home/$MY_USER/.zlogin"
chmod 0644 "/home/$MY_USER/.zlogin"

ssh-keygen -A

echo "========================================"
echo " claude-ssh"
echo "========================================"
echo " User:  $MY_USER"
echo " SSH:   port 22 (mapped to 2222)"
echo " Host:  $(hostname)"
echo "========================================"

/usr/sbin/sshd -e

exec tail -f /dev/null
