#!/bin/bash
# =============================================================================
# SCRIPT    : 01_install_postgresql.sh
# SERVER    : Server DB & Storage
# PURPOSE   : Install PostgreSQL (bare metal / systemd) on Ubuntu 24.04
# AUTHOR    : DevOps Setup
#


set -euo pipefail  # Exit on error, undefined var, pipe failure

# =============================================================================
# ⚙️  KONFIGURASI - SESUAIKAN SEBELUM MENJALANKAN
# =============================================================================

# TODO: Ganti versi ini setelah cek di server dev dengan: psql --version
# Contoh nilai: 14 | 15 | 16 | 17
POSTGRES_VERSION="16"

# Timezone server (sesuaikan jika perlu)
TIMEZONE="Asia/Jakarta"

# Port PostgreSQL (default 5432, ubah jika conflict)
POSTGRES_PORT="5432"

# =============================================================================
# WARNA OUTPUT
# =============================================================================
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# =============================================================================
# HELPER FUNCTIONS
# =============================================================================
log_info()    { echo -e "${BLUE}[INFO]${NC}  $1"; }
log_success() { echo -e "${GREEN}[OK]${NC}    $1"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $1"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

check_root() {
    if [[ "$EUID" -ne 0 ]]; then
        log_error "Script ini harus dijalankan sebagai root. Gunakan: sudo bash $0"
    fi
}

check_os() {
    if ! grep -q "Ubuntu" /etc/os-release; then
        log_error "Script ini hanya untuk Ubuntu. OS yang terdeteksi bukan Ubuntu."
    fi
    OS_VERSION=$(grep VERSION_ID /etc/os-release | cut -d'"' -f2)
    log_info "OS terdeteksi: Ubuntu $OS_VERSION"
}

# =============================================================================
# MAIN INSTALLATION
# =============================================================================

main() {
    echo ""
    echo "============================================================"
    echo "  PostgreSQL $POSTGRES_VERSION - Installation Script"
    echo "  Target OS : Ubuntu 24.04"
    echo "  Server    : Server DB & Storage"
    echo "============================================================"
    echo ""

    # --- Pre-check ---
    check_root
    check_os

    # --- Step 1: Update system ---
    log_info "Step 1/7 - Update package list..."
    apt-get update -y
    log_success "Package list updated."

    # --- Step 2: Install dependencies ---
    log_info "Step 2/7 - Install dependencies..."
    apt-get install -y \
        curl \
        ca-certificates \
        gnupg \
        lsb-release \
        apt-transport-https
    log_success "Dependencies installed."

    # --- Step 3: Add PostgreSQL official APT repo ---
    log_info "Step 3/7 - Menambahkan PostgreSQL official repository..."

    # Import signing key
    install -d /usr/share/postgresql-common/pgdg
    curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc \
        -o /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc

    # Add repo
    sh -c 'echo "deb [signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.asc] \
        https://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" \
        > /etc/apt/sources.list.d/pgdg.list'

    apt-get update -y
    log_success "PostgreSQL repository added."

    # --- Step 4: Install PostgreSQL ---
    log_info "Step 4/7 - Installing PostgreSQL $POSTGRES_VERSION..."
    apt-get install -y postgresql-$POSTGRES_VERSION postgresql-client-$POSTGRES_VERSION
    log_success "PostgreSQL $POSTGRES_VERSION installed."

    # --- Step 5: Configure port (jika bukan default) ---
    log_info "Step 5/7 - Konfigurasi port PostgreSQL..."
    PG_CONF="/etc/postgresql/$POSTGRES_VERSION/main/postgresql.conf"

    if [[ -f "$PG_CONF" ]]; then
        # Backup config dulu
        cp "$PG_CONF" "${PG_CONF}.backup.$(date +%Y%m%d%H%M%S)"
        log_info "Backup config: ${PG_CONF}.backup.*"

        # Set port
        sed -i "s/^#port = 5432/port = $POSTGRES_PORT/" "$PG_CONF"
        sed -i "s/^port = .*/port = $POSTGRES_PORT/" "$PG_CONF"

        # Set timezone
        sed -i "s|^#timezone = .*|timezone = '$TIMEZONE'|" "$PG_CONF"
        sed -i "s|^timezone = .*|timezone = '$TIMEZONE'|" "$PG_CONF"

        # Set listen_addresses (localhost only - aman untuk default)
        # TODO: Jika aplikasi di server lain perlu akses, ubah ke '*' atau IP spesifik
        # sed -i "s/^#listen_addresses = 'localhost'/listen_addresses = '*'/" "$PG_CONF"
        log_success "PostgreSQL config updated (port: $POSTGRES_PORT, timezone: $TIMEZONE)."
    else
        log_warn "Config file tidak ditemukan di $PG_CONF, skip konfigurasi port."
    fi

    # --- Step 6: Enable & start service ---
    log_info "Step 6/7 - Enable dan start PostgreSQL service..."
    systemctl enable postgresql
    systemctl restart postgresql

    # Verify service running
    sleep 2
    if systemctl is-active --quiet postgresql; then
        log_success "PostgreSQL service is running."
    else
        log_error "PostgreSQL service gagal start. Cek: journalctl -u postgresql -n 50"
    fi

    # --- Step 7: Verifikasi instalasi ---
    log_info "Step 7/7 - Verifikasi instalasi..."
    INSTALLED_VERSION=$(sudo -u postgres psql -t -c "SELECT version();" 2>/dev/null | head -1 | xargs)
    log_success "PostgreSQL terinstall: $INSTALLED_VERSION"

    # Tampilkan status
    systemctl status postgresql --no-pager -l

    # =============================================================================
    # SUMMARY
    # =============================================================================
    echo ""
    echo "============================================================"
    echo -e "${GREEN}  ✅ INSTALASI POSTGRESQL SELESAI${NC}"
    echo "============================================================"
    echo ""
    echo "  Version   : PostgreSQL $POSTGRES_VERSION"
    echo "  Port      : $POSTGRES_PORT"
    echo "  Timezone  : $TIMEZONE"
    echo "  Data dir  : /var/lib/postgresql/$POSTGRES_VERSION/main"
    echo "  Config    : /etc/postgresql/$POSTGRES_VERSION/main/postgresql.conf"
    echo "  Log       : /var/log/postgresql/"
    echo ""
    echo -e "${YELLOW}  📋 LANGKAH SELANJUTNYA (belum dilakukan):${NC}"
    echo "     → 02_setup_postgresql_db.sh   : Create DB, user & permission"
    echo "     → 03_import_schema.sh          : Import schema dari server dev"
    echo ""
    echo -e "${YELLOW}  ⚠️  TODO setelah punya akses server dev:${NC}"
    echo "     1. Cek versi exact: psql --version  (saat ini pakai: $POSTGRES_VERSION)"
    echo "     2. Cek daftar DB  : psql -U postgres -c '\l'"
    echo "     3. Export schema  : pg_dump -U postgres -s <dbname> > schema.sql"
    echo "     4. Sesuaikan POSTGRES_VERSION di atas jika beda"
    echo ""
    echo "  Untuk masuk ke psql: sudo -u postgres psql"
    echo "============================================================"
}

main "$@"