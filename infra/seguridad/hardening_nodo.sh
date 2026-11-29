#!/usr/bin/env bash
# Endurecimiento de un nodo Linux (Ubuntu Server 22.04/24.04) de Craftcito.
# Aplica: SSH solo con llaves, firewall por lista blanca (UFW), fail2ban (IPS),
# AIDE (integridad de archivos), auditd (bitácora de accesos), actualizaciones
# automáticas y parámetros de kernel. Ejecutar COMO ROOT en el nodo propio:
#
#   sudo ROL=bd ADMIN_RED=10.8.0.0/24 bash hardening_nodo.sh
#
# ROL: bd (PostgreSQL 5432), api (gateway 443/80) o mongo (27017).
# ADMIN_RED: red de la VPN WireGuard desde la que se administra (SSH y BD).
# ANTES de ejecutar: copia tu llave pública a ~/.ssh/authorized_keys y prueba
# que entras con ella; de lo contrario perderás el acceso SSH.
set -euo pipefail

ROL="${ROL:?Define ROL=bd|api|mongo}"
ADMIN_RED="${ADMIN_RED:-10.8.0.0/24}"
WG_PUERTO="${WG_PUERTO:-51820}"

[ "$(id -u)" -eq 0 ] || { echo "Ejecuta como root"; exit 1; }
for usuario_home in /root /home/*; do
  if [ -s "$usuario_home/.ssh/authorized_keys" ]; then HAY_LLAVE=1; fi
done
[ "${HAY_LLAVE:-0}" = 1 ] || { echo "No hay authorized_keys: aborta para no bloquear SSH"; exit 1; }

echo "== Paquetes"
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq ufw fail2ban aide auditd \
  unattended-upgrades wireguard tcpdump >/dev/null

echo "== SSH: solo llaves, sin root, sin reenvíos"
cat > /etc/ssh/sshd_config.d/99-craftcito.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
AuthenticationMethods publickey
MaxAuthTries 3
LoginGraceTime 30
X11Forwarding no
AllowTcpForwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
LogLevel VERBOSE
EOF
sshd -t && systemctl reload ssh

echo "== Firewall (ACL por lista blanca)"
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing
ufw logging medium                       # bitácora de uso de red: /var/log/ufw.log
ufw allow "$WG_PUERTO"/udp comment 'WireGuard'
ufw allow from "$ADMIN_RED" to any port 22 proto tcp comment 'SSH solo por VPN'
case "$ROL" in
  bd)    ufw allow from "$ADMIN_RED" to any port 5432 proto tcp comment 'PostgreSQL solo por VPN' ;;
  mongo) ufw allow from "$ADMIN_RED" to any port 27017 proto tcp comment 'MongoDB solo por VPN' ;;
  api)   ufw allow 443/tcp comment 'HTTPS gateway'; ufw allow 80/tcp comment 'Redirección a HTTPS' ;;
  *) echo "ROL desconocido"; exit 1 ;;
esac
ufw --force enable
ufw status verbose

echo "== fail2ban: bloqueo de fuerza bruta SSH"
cat > /etc/fail2ban/jail.d/craftcito.conf <<'EOF'
[sshd]
enabled = true
maxretry = 4
findtime = 10m
bantime = 1h
EOF
systemctl enable --now fail2ban >/dev/null

echo "== auditd: accesos y cambios a archivos sensibles"
cat > /etc/audit/rules.d/craftcito.rules <<'EOF'
-w /etc/ssh/sshd_config -p wa -k ssh_config
-w /etc/ssh/sshd_config.d/ -p wa -k ssh_config
-w /etc/passwd -p wa -k identidades
-w /etc/shadow -p wa -k identidades
-w /etc/sudoers -p wa -k privilegios
-w /etc/wireguard/ -p wa -k vpn
-a always,exit -F arch=b64 -S execve -F euid=0 -k comandos_root
EOF
augenrules --load >/dev/null && systemctl enable --now auditd >/dev/null

echo "== Kernel"
cat > /etc/sysctl.d/99-craftcito.conf <<'EOF'
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.tcp_syncookies = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
kernel.kptr_restrict = 2
kernel.dmesg_restrict = 1
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
EOF
sysctl --system >/dev/null

echo "== Servicios innecesarios"
for servicio in avahi-daemon cups bluetooth; do
  systemctl disable --now "$servicio" 2>/dev/null || true
done

echo "== Actualizaciones de seguridad automáticas"
dpkg-reconfigure -f noninteractive unattended-upgrades

echo "== AIDE: línea base de integridad (detección de intrusos en el host)"
aideinit -y -f >/dev/null 2>&1 || aide --init
cp -f /var/lib/aide/aide.db.new /var/lib/aide/aide.db 2>/dev/null || true
echo "Revisar cambios con: sudo aide --check"

echo "Endurecimiento aplicado. Verifica con: bash verificar_nodo.sh"
