
#!/bin/bash

# ============================================================
# CYBERPATRIOT 19 - DEBIAN 12 MASTER RECONNAISSANCE
# READ-ONLY SECURITY AUDIT
# Does NOT modify system configuration.
# ============================================================

set -u
export LC_ALL=C

REPORT="$PWD/debian_security_audit_$(date +%Y%m%d_%H%M%S).txt"

if [[ $EUID -ne 0 ]]; then
    echo "Run this script as root:"
    echo "sudo bash debian_audit.sh"
    exit 1
fi

exec > >(tee "$REPORT") 2>&1

section() {
    echo
    echo "============================================================"
    echo " $1"
    echo "============================================================"
}

check() {
    echo
    echo "[CHECK] $1"
}

command -v systemctl >/dev/null 2>&1 || {
    echo "systemd/systemctl unavailable. Aborting."
    exit 1
}

section "1. SYSTEM INFORMATION"

hostnamectl 2>/dev/null
cat /etc/os-release
uname -a
uptime
date
timedatectl 2>/dev/null

section "2. CURRENT USER AND PRIVILEGES"

whoami
id
groups

check "Accounts with UID 0"
awk -F: '$3 == 0 {print $1 " UID=" $3}' /etc/passwd

check "Sudo group members"
getent group sudo

check "All local users"
awk -F: '{
    printf "%-25s UID=%-8s GID=%-8s HOME=%-25s SHELL=%s\n",
    $1,$3,$4,$6,$7
}' /etc/passwd

check "Password/account status (no password hashes)"
while IFS=: read -r user _; do
    passwd -S "$user" 2>/dev/null || true
done < /etc/passwd

section "3. SUDO CONFIGURATION"

visudo -c 2>&1

echo
echo "--- /etc/sudoers permissions ---"
stat /etc/sudoers 2>/dev/null

echo
echo "--- Sudoers directory ---"
ls -la /etc/sudoers.d/ 2>/dev/null

echo
echo "--- Sudoers configuration (comments omitted) ---"
grep -RhnEv '^[[:space:]]*(#|$)' \
    /etc/sudoers /etc/sudoers.d/ 2>/dev/null

section "4. SSH SECURITY"

if command -v sshd >/dev/null 2>&1; then
    echo "--- Effective SSH configuration ---"
    sshd -T 2>/dev/null | grep -Ei \
    '^(permitrootlogin|passwordauthentication|pubkeyauthentication|permitemptypasswords|port|x11forwarding|maxauthtries|allowusers|allowgroups|denyusers|denygroups|clientaliveinterval|clientalivecountmax) '
else
    echo "OpenSSH server binary not found."
fi

echo
echo "--- SSH configuration files ---"
ls -la /etc/ssh/ 2>/dev/null

echo
echo "--- SSH configuration directives ---"
grep -RhnEi \
'^[[:space:]]*(PermitRootLogin|PasswordAuthentication|PubkeyAuthentication|PermitEmptyPasswords|Port|AllowUsers|AllowGroups|DenyUsers|DenyGroups|MaxAuthTries)' \
/etc/ssh/sshd_config /etc/ssh/sshd_config.d/ 2>/dev/null

section "5. FIREWALL STATUS"

if command -v ufw >/dev/null 2>&1; then
    ufw status verbose
else
    echo "UFW not installed."
fi

echo
echo "--- nftables ---"
if command -v nft >/dev/null 2>&1; then
    nft list ruleset 2>&1
else
    echo "nft unavailable."
fi

echo
echo "--- iptables ---"
if command -v iptables >/dev/null 2>&1; then
    iptables -S 2>&1
else
    echo "iptables unavailable."
fi

section "6. NETWORK CONNECTIONS AND LISTENING PORTS"

ip -brief address
ip route
ss -tulpn
ss -ant

section "7. RUNNING SERVICES"

systemctl --type=service --state=running --no-pager

section "8. ENABLED SERVICES"

systemctl list-unit-files --type=service \
--state=enabled --no-pager

section "9. FAILED SERVICES"

systemctl --failed --no-pager

section "10. INSTALLED PACKAGES"

dpkg-query -W -f='${binary:Package}\t${Version}\n' 2>/dev/null

section "11. AVAILABLE PACKAGE UPDATES"

apt list --upgradable 2>/dev/null

section "12. AUTOMATIC UPDATE CONFIGURATION"

systemctl status unattended-upgrades --no-pager 2>&1

echo
ls -l /etc/apt/apt.conf.d/20auto-upgrades \
2>/dev/null

echo
cat /etc/apt/apt.conf.d/20auto-upgrades \
2>/dev/null

section "13. IMPORTANT FILE PERMISSIONS"

for file in \
    /etc/passwd \
    /etc/shadow \
    /etc/group \
    /etc/gshadow \
    /etc/sudoers \
    /etc/ssh/sshd_config
do
    if [[ -e "$file" ]]; then
        stat -c '%A %a %U:%G %n' "$file"
    fi
done

echo
echo "--- Critical directory permissions ---"
for dir in /etc /root /home /tmp /var/tmp; do
    if [[ -d "$dir" ]]; then
        stat -c '%A %a %U:%G %n' "$dir"
    fi
done

section "14. KERNEL SECURITY SETTINGS"

for setting in \
    net.ipv4.ip_forward \
    net.ipv4.conf.all.accept_redirects \
    net.ipv4.conf.default.accept_redirects \
    net.ipv4.conf.all.send_redirects \
    net.ipv4.conf.all.rp_filter \
    net.ipv4.tcp_syncookies \
    kernel.randomize_va_space \
    kernel.dmesg_restrict \
    kernel.kptr_restrict \
    kernel.yama.ptrace_scope
do
    sysctl "$setting" 2>/dev/null || true
done

section "15. SYSCTL CONFIGURATION FILES"

grep -RhnEv '^[[:space:]]*(#|$)' \
    /etc/sysctl.conf /etc/sysctl.d/ 2>/dev/null

section "16. LOGIN AND AUTHENTICATION CONFIGURATION"

echo "--- PAM configuration files ---"
ls -la /etc/pam.d/

echo
echo "--- Login definitions ---"
grep -Ev '^[[:space:]]*(#|$)' \
    /etc/login.defs 2>/dev/null

echo
echo "--- Password quality configuration ---"
grep -RhnEv '^[[:space:]]*(#|$)' \
    /etc/security/pwquality.conf \
    /etc/security/pwquality.conf.d/ 2>/dev/null

section "17. CRON AND SCHEDULED TASKS"

ls -la /etc/cron.d/ 2>/dev/null
ls -la /etc/cron.daily/ 2>/dev/null
ls -la /etc/cron.hourly/ 2>/dev/null
ls -la /etc/cron.weekly/ 2>/dev/null
ls -la /etc/cron.monthly/ 2>/dev/null

systemctl list-timers --all --no-pager

section "18. MOUNTED FILESYSTEMS"

findmnt
df -hT

section "19. STORAGE AND DISK INFORMATION"

lsblk -f

section "20. SYSTEM LOG REVIEW"

journalctl -p warning -n 50 --no-pager 2>&1

section "21. RECENT LOGIN HISTORY"

last -n 20 2>/dev/null

section "22. FILESYSTEM SECURITY OPTIONS"

findmnt -no TARGET,OPTIONS / /tmp /var/tmp /home 2>/dev/null

section "23. WORLD-WRITABLE FILES IN IMPORTANT CONFIG DIRECTORIES"

find /etc /usr/local -xdev -type f -perm -0002 \
    -printf '%M %u:%g %p\n' 2>/dev/null

section "24. SUID AND SGID EXECUTABLE INVENTORY"

find /usr/bin /usr/sbin /bin /sbin -xdev \
    -type f \( -perm -4000 -o -perm -2000 \) \
    -printf '%M %u:%g %p\n' 2>/dev/null

section "25. END OF AUDIT"

echo "Audit completed."
echo "Report saved to:"
echo "$REPORT"

echo
echo "NO SYSTEM CONFIGURATION WAS MODIFIED."
