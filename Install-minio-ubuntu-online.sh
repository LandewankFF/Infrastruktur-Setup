#!/bin/bash
set -e

# ==========================================================
# MinIO Installation Script
# OS      : Ubuntu Server 24.04
# Port    : 9000 API, 9001 Console
# ==========================================================

# Konfigurasi akun admin MinIO
MINIO_ROOT_USER="masukan username"
MINIO_ROOT_PASSWORD="masukan password"

# Lokasi data dan port layanan MinIO
MINIO_DATA_DIR="/minio/data"
MINIO_API_PORT="9000"
MINIO_CONSOLE_PORT="9001"

# Lokasi binary MinIO dan file environment untuk service
MINIO_BIN="/usr/local/bin/minio"
MINIO_ENV="/etc/default/minio"

# User dan group sistem yang akan menjalankan service MinIO
MINIO_USER="minio-user"
MINIO_GROUP="minio-user"

# Pengaturan firewall dan SSH
ENABLE_UFW="true"
SSH_PORT="22"

echo "=== Start MinIO Installation on Ubuntu 24.04 ==="

# Menampilkan informasi OS untuk memastikan lingkungan yang benar
echo "[1/12] Check OS"
cat /etc/os-release

# Menyiapkan akses sudo agar skrip bisa menjalankan perintah dengan hak root jika perlu
echo "[2/12] Prepare sudo command"
if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
else
    SUDO="sudo"
fi

# Menginstall paket-paket yang dibutuhkan untuk menjalankan MinIO dan firewall
echo "[3/12] Install required packages"
$SUDO apt update
$SUDO apt install -y curl wget ufw ca-certificates iproute2

# Mengatur firewall agar port SSH dan MinIO bisa diakses dari luar
echo "[4/12] Configure UFW firewall"
if [ "$ENABLE_UFW" = "true" ]; then
    echo "Allow SSH port ${SSH_PORT}/tcp"
    $SUDO ufw allow ${SSH_PORT}/tcp

    echo "Allow MinIO API port ${MINIO_API_PORT}/tcp"
    $SUDO ufw allow ${MINIO_API_PORT}/tcp

    echo "Allow MinIO Console port ${MINIO_CONSOLE_PORT}/tcp"
    $SUDO ufw allow ${MINIO_CONSOLE_PORT}/tcp

    echo "Enable UFW"
    $SUDO ufw --force enable

    echo "UFW status:"
    $SUDO ufw status verbose
else
    echo "UFW configuration skipped"
fi

# Membuat user sistem khusus agar MinIO berjalan dengan akun yang aman dan terisolasi
echo "[5/12] Create MinIO system user"
if id "${MINIO_USER}" >/dev/null 2>&1; then
    echo "User ${MINIO_USER} already exists"
else
    $SUDO useradd --system --user-group --home-dir ${MINIO_DATA_DIR} --shell /usr/sbin/nologin ${MINIO_USER}
fi

# Membuat direktori penyimpanan data MinIO dan memberi hak akses ke user MinIO
echo "[6/12] Create MinIO data directory"
$SUDO mkdir -p ${MINIO_DATA_DIR}
$SUDO chown -R ${MINIO_USER}:${MINIO_GROUP} ${MINIO_DATA_DIR}
$SUDO chmod 750 ${MINIO_DATA_DIR}

# Mengunduh atau memakai binary MinIO lalu memasangnya ke sistem
echo "[7/12] Install MinIO binary"
if [ -f "/tmp/minio" ]; then
    echo "Using local MinIO binary from /tmp/minio"
    $SUDO install -o root -g root -m 755 /tmp/minio ${MINIO_BIN}
else
    echo "Downloading MinIO binary"
    curl -fL --retry 3 -o /tmp/minio https://dl.min.io/server/minio/release/linux-amd64/minio
    $SUDO install -o root -g root -m 755 /tmp/minio ${MINIO_BIN}
fi

# Memeriksa apakah binary MinIO berhasil terinstall dan bisa dijalankan
echo "[8/12] Validate MinIO binary"
${MINIO_BIN} --version

# Menyimpan konfigurasi MinIO ke file environment agar service bisa membacanya
echo "[9/12] Create MinIO environment file"
$SUDO tee ${MINIO_ENV} > /dev/null <<EOF
MINIO_ROOT_USER="${MINIO_ROOT_USER}"
MINIO_ROOT_PASSWORD="${MINIO_ROOT_PASSWORD}"
MINIO_VOLUMES="${MINIO_DATA_DIR}"
MINIO_OPTS="--address :${MINIO_API_PORT} --console-address :${MINIO_CONSOLE_PORT}"
EOF

$SUDO chmod 600 ${MINIO_ENV}
$SUDO chown root:root ${MINIO_ENV}

# Membuat service systemd agar MinIO bisa jalan otomatis saat server boot
echo "[10/12] Create MinIO systemd service"
$SUDO tee /etc/systemd/system/minio.service > /dev/null <<EOF
[Unit]
Description=MinIO Object Storage Server
Documentation=https://min.io/docs/minio/linux/index.html
After=network-online.target
Wants=network-online.target

[Service]
User=${MINIO_USER}
Group=${MINIO_GROUP}
EnvironmentFile=${MINIO_ENV}
ExecStart=${MINIO_BIN} server \$MINIO_OPTS \$MINIO_VOLUMES
Restart=always
RestartSec=5
LimitNOFILE=65536
TimeoutStopSec=infinity
SendSIGKILL=no

[Install]
# Menjadikan service aktif saat sistem masuk mode multi-user, artinya otomatis saat boot
WantedBy=multi-user.target
EOF

# Mengaktifkan dan menjalankan service MinIO agar langsung berjalan
echo "[11/12] Enable and start MinIO service"
$SUDO systemctl daemon-reload
$SUDO systemctl enable minio
$SUDO systemctl restart minio

echo "[12/12] Check MinIO status and listening ports"
echo "=== MinIO Service Status ==="
$SUDO systemctl status minio --no-pager

echo "=== MinIO Listening Port Check ==="
$SUDO ss -tulpn | grep -E "${MINIO_API_PORT}|${MINIO_CONSOLE_PORT}" || true

SERVER_IP=$(hostname -I | awk '{print $1}')

echo "=== MinIO Installation Completed ==="
echo "MinIO API     : http://${SERVER_IP}:${MINIO_API_PORT}"
echo "MinIO Console : http://${SERVER_IP}:${MINIO_CONSOLE_PORT}"
echo "Username      : ${MINIO_ROOT_USER}"
echo "Password      : ${MINIO_ROOT_PASSWORD}"