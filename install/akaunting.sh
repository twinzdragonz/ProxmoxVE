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

function install_akaunting() {
  msg_info "Installing dependencies"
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
    php-zip

  systemctl enable mariadb --now

  DB_NAME="akaunting"
  DB_USER="akaunting"
  DB_PASS="$(openssl rand -base64 16)"

  msg_info "Configuring database"

  # Check if database exists
  DB_EXISTS=$(mysql -e "SHOW DATABASES LIKE '${DB_NAME}';" | grep "${DB_NAME}" || true)
  
  if [[ -z "$DB_EXISTS" ]]; then
      mysql -e "CREATE DATABASE ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
      mysql -e "CREATE USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';"
      mysql -e "GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';"
      mysql -e "FLUSH PRIVILEGES;"
      echo "${DB_PASS}" >/root/akaunting_db_password
      chmod 600 /root/akaunting_db_password
      msg_ok "Database ${DB_NAME} created successfully"
  else
      msg_warn "Database ${DB_NAME} already exists — skipping creation"
  fi
  
  msg_info "Downloading Akaunting"
  mkdir -p /var/www/akaunting
  curl -fsSL https://github.com/akaunting/akaunting/releases/latest/download/Akaunting.zip -o /tmp/akaunting.zip
  unzip /tmp/akaunting.zip -d /var/www/akaunting

  chown -R www-data:www-data /var/www/akaunting
  chmod -R 755 /var/www/akaunting

  msg_info "Configuring Nginx"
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

  echo "${DB_PASS}" >/root/akaunting_db_password
  chmod 600 /root/akaunting_db_password

  msg_ok "Akaunting installed successfully"
}

start
build_container
description

msg_info "Setting up ${APP}"
install_akaunting

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW} Access it using the following URL:${CL}"
echo -e "${TAB}${GATEWAY}${BGN}http://${IP}${CL}"
echo -e "${INFO}${YW} Database credentials stored at:${CL}"
echo -e "${TAB}${BGN}/root/akaunting_db_password${CL}"
