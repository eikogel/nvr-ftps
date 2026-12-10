#!/bin/sh
set -e

mkdir -p /var/run/vsftpd/empty
echo /usr/sbin/nologin >> /etc/shells
FTP_USER="${FTP_USER:-nvrupload}"
FTP_PASS="${FTP_PASS:?ERROR: set FTP_PASS in .env}"
SERVER_IP="${SERVER_IP:?ERROR: set SERVER_IP to your servers public IPv4 in .env}"

# Dedicated upload user, no login shell
if ! id "$FTP_USER" >/dev/null 2>&1; then
  useradd -m -d "/home/$FTP_USER" -s /usr/sbin/nologin "$FTP_USER"
fi
echo "$FTP_USER:$FTP_PASS" | chpasswd

# TLS certificate — persisted in /certs so it survives container rebuilds
CERT=/certs/vsftpd.pem
if [ ! -f "$CERT" ]; then
  openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout "$CERT" -out "$CERT" -subj "/CN=$SERVER_IP"
fi

cat > /etc/vsftpd.conf <<EOF
listen=YES
listen_ipv6=NO
anonymous_enable=NO
local_enable=YES
write_enable=YES

# Chroot: the user can only see their home directory
chroot_local_user=YES
allow_writeable_chroot=YES

# Passive mode (host networking: ports hit the host directly)
pasv_enable=YES
pasv_min_port=40000
pasv_max_port=40100
pasv_address=$SERVER_IP

# Explicit FTPS: TLS forced on control AND data connections
ssl_enable=YES
allow_anon_ssl=NO
force_local_logins_ssl=YES
force_local_data_ssl=YES
require_ssl_reuse=NO
ssl_sslv2=NO
ssl_sslv3=NO
ssl_tlsv1=YES

rsa_cert_file=$CERT
rsa_private_key_file=$CERT

# Evidence trail
xferlog_enable=YES
xferlog_file=/var/log/vsftpd/xferlog.log
xferlog_std_format=YES
dual_log_enable=YES
vsftpd_log_file=/var/log/vsftpd/vsftpd.log
EOF

exec /usr/sbin/vsftpd /etc/vsftpd.conf
