#!/usr/bin/env bash
# Lista de verificación del endurecimiento (no modifica nada). Ejecutar con sudo
# y guardar la salida como evidencia:  sudo bash verificar_nodo.sh | tee evidencia.txt
set -u
ok() { printf '[OK]   %s\n' "$1"; }
mal() { printf '[FALLA] %s\n' "$1"; }
revisa() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else mal "$1"; fi; }

echo "Nodo: $(hostname) · $(date -Iseconds)"
revisa "SSH sin contraseñas"        "sshd -T | grep -qx 'passwordauthentication no'"
revisa "SSH sin root"               "sshd -T | grep -qx 'permitrootlogin no'"
revisa "Firewall activo"            "ufw status | grep -q 'Status: active'"
revisa "Entrada denegada por omisión" "ufw status verbose | grep -q 'deny (incoming)'"
revisa "fail2ban vigila sshd"       "fail2ban-client status sshd"
revisa "auditd activo"              "systemctl is-active auditd"
revisa "Reglas de auditoría cargadas" "auditctl -l | grep -q ssh_config"
revisa "Base AIDE presente"         "test -s /var/lib/aide/aide.db"
revisa "WireGuard levantado"        "wg show wg0"
revisa "SYN cookies"                "sysctl -n net.ipv4.tcp_syncookies | grep -qx 1"
echo
echo "Puertos en escucha:"; ss -tulpn | awk 'NR==1 || /LISTEN|UNCONN/'
echo
echo "Reglas del firewall:"; ufw status numbered
echo
echo "Últimos bloqueos del firewall:"; grep -h 'UFW BLOCK' /var/log/ufw.log 2>/dev/null | tail -n 5
echo "Últimos accesos SSH:"; journalctl -u ssh --since '-1 day' --no-pager 2>/dev/null | grep -E 'Accepted|Failed' | tail -n 5
