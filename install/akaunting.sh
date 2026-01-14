#!/usr/bin/env bash
source <(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/misc/build.func)
# Copyright (c) 2021-2026 community-scripts ORG
# Author: Azfar Azman
# License: MIT
# Source: https://github.com/akaunting/akaunting

APP="Akaunting"
var_tags="${var_tags:-accounting;finance;erp}"
var_cpu="${var_cpu:-1}"
var_ram="${var_ram:-2048}"
var_disk="${var_disk:-8}"
var_os="${var_os:-debian}"
var_version="${var_version:-12}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources
  if [[ ! -d /var/www/akaunting ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi
  msg_error "To update ${APP}, use the web interface."
  exit
}

function install_dependencies() {
  msg_info "Installing dependencies..."
  apt update
  apt install -y \
    nginx \
    mariadb-server \
    unzip \
    curl \
    php \
    php-fpm \
    php-cli \
    php-mysql \
    php-gd \
    php-curl \
    php-mbstring \
    php-xml \
    php-bcmath \
    php-intl \
    php-zip \
    ca-certificates
  systemctl enable mariadb --now
  msg_ok "Dependencies installed"
}

function setup_database() {
  DB_NAME="akaunting"
  DB_USER="akaunting"
  DB_PASS_FILE="/root/akaunting_db_password"

  # Check if DB exists
  DB_EXISTS=$(mysql -e "SHOW DATABASES LIKE '${DB_NAME}';" | grep "${DB_NAME}" || true)

  if [[ -z "$DB_EXISTS" ]]; then
    DB_PASS="$(openssl rand -base64 16)"
    msg_info "Creating database and user..."
    mysql -e "CREATE DATABASE ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
    mysql -e "CREATE USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';"
    mysql -e "GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';"
    mysql -e "FLUSH PRIVILEGES;"
    echo "${DB_PASS}" > "$DB_PASS_FILE"
    chmod 600 "$DB_PASS_FILE"
    msg_ok "Database and user created successfully"
  else
    msg_warn "Database ${DB_NAME} already exists — skipping creation"
    if [[ ! -f "$DB_PASS_FILE" ]]; then
      msg_warn "Database password file not found, please manually confirm credentials"
    fi
  fi
}

function download_akaunting() {
  APP_DIR="/var/www/akaunting"
  TMP_ZIP="/tmp/akaunting.zip"

  # Backup old installation if exists
  if [[ -d "$APP_DIR" ]]; then
    msg_warn "Existing Akaunting installation found, backing up..."
    mv "$APP_DIR" "${APP_DIR}_backup_$(date +%F_%T)"
    msg_ok "Backup completed"
  fi

  # Fetch latest release tag
  msg_info "Fetching latest Akaunting release version..."
  VERSION=$(curl -fsSL https://api.github.com/repos/akaunting/akaunting/releases/latest \
            | grep -Po '"tag_name": "\K.*?(?=")')

  if [[ -z "$VERSION" ]]; then
    msg_error "Failed to fetch latest release version from GitHub API"
    exit 1
  fi
  msg_ok "Latest release: $VERSION"

  # Construct asset name dynamically
  ASSET="Akaunting_${VERSION}-Stable.zip"
  DOWNLOAD_URL="https://github.com/akaunting/akaunting/releases/download/${VERSION}/${ASSET}"

  # Download the release ZIP
  msg_info "Downloading $ASSET..."
  curl -fsSL -L "$DOWNLOAD_URL" -o "$TMP_ZIP" || {
    msg_error "Failed to download $ASSET from GitHub"
    exit 1
  }
  msg_ok "$ASSET downloaded successfully"

  # Extract ZIP
  mkdir -p "$APP_DIR"
  unzip -q "$TMP_ZIP" -d "$APP_DIR"
  
  # Cleanup temp ZIP
  rm -f "$TMP_ZIP"

  # Set permissions
  chown -R www-data:www-data "$APP_DIR"
  chmod -R 755 "$APP_DIR"

  msg_ok "Akaunting $VERSION installed successfully at $APP_DIR"
}



function configure_nginx() {
  msg_info "Configuring Nginx..."
  cat <<EOF >/etc/nginx/sites-available/akaunting
server {
    listen 80;
    server_name _;

    root /var/www/akaunting;
    index index.php index.html;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php-fpm.sock;
    }

    location ~ /\. {
        deny all;
    }
}
EOF

  ln -sf /etc/nginx/sites-available/akaunting /etc/nginx/sites-enabled/akaunting
  rm -f /etc/nginx/sites-enabled/default
  systemctl restart nginx php-fpm
  msg_ok "Nginx configured"
}

# -------------------------------
# Start Installer
# -------------------------------
start
build_container
description

msg_info "Setting up ${APP}"
install_dependencies
setup_database
download_akaunting
configure_nginx

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW} Access it using the following URL:${CL}"
echo -e "${TAB}${GATEWAY}${BGN}http://${IP}${CL}"
echo -e "${INFO}${YW} Database credentials stored at:${CL}"
echo -e "${TAB}${BGN}/root/akaunting_db_password${CL}"
