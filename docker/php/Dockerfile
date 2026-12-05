ARG PHP_VERSION

FROM php:${PHP_VERSION}-fpm

# install php-ext
# gd with FreeType: the 2D barcode labels write their text with imagettftext()
# poppler-utils: pdftotext, so the search of the attachments (7.4) reads the text of PDF files
RUN apt-get update && apt-get install -y git wget gnupg vim unzip libxml2-dev libpng-dev libjpeg62-turbo-dev libfreetype6-dev libzip-dev libonig-dev default-mysql-client libldap2-dev poppler-utils\
  && docker-php-ext-configure gd --with-freetype --with-jpeg\
  && docker-php-ext-install mbstring gd zip pdo_mysql ftp ldap\
  && (php -m | grep -qx dom || docker-php-ext-install dom)\
  && apt-get clean && rm -rf /var/lib/apt/lists/*

# the MariaDB client: see mariadb-client.cnf
# (chmod: the client ignores a world-writable file, e.g. one built from a Windows drive)
COPY mariadb-client.cnf /etc/mysql/mariadb.conf.d/90-exment-client.cnf
RUN chmod 0644 /etc/mysql/mariadb.conf.d/90-exment-client.cnf

# install pre sql server driver
# (the Microsoft repository of the Debian of the image, 12 bookworm or 13 trixie, read from
#  /etc/os-release; its package packages-microsoft-prod brings the list and the keys that sign it:
#  Debian 13's repository is signed with a newer key than microsoft.asc)
RUN . /etc/os-release \
  && curl -fsSL -o /tmp/packages-microsoft-prod.deb "https://packages.microsoft.com/config/debian/${VERSION_ID}/packages-microsoft-prod.deb" \
  && dpkg -i /tmp/packages-microsoft-prod.deb \
  && rm /tmp/packages-microsoft-prod.deb \
  && apt-get update \
  && apt-get install -y unixodbc-dev libgssapi-krb5-2 \
  && ACCEPT_EULA=Y apt-get install -y msodbcsql18 mssql-tools18 \
  && apt-get clean && rm -rf /var/lib/apt/lists/*

# install sql server driver
# (PHP 8.5: the drivers 5.12 do not build yet; the image is made without them, SQL Server cannot be used on it)
RUN if php -r 'exit(PHP_VERSION_ID >= 80500 ? 0 : 1);'; then echo "PHP 8.5 or later: no SQL Server driver"; else pecl install sqlsrv-5.12.0 && pecl install pdo_sqlsrv-5.12.0 && docker-php-ext-enable sqlsrv && docker-php-ext-enable pdo_sqlsrv; fi

# install PCOV for fast code coverage (disabled by default; enabled per-run via -d pcov.enabled=1)
RUN pecl install pcov-1.0.12 && docker-php-ext-enable pcov

# install composer (the installer is checked against the signature Composer publishes)
RUN curl -fsSL -o /tmp/composer-setup.php https://getcomposer.org/installer \
  && curl -fsSL -o /tmp/composer-setup.sig https://composer.github.io/installer.sig \
  && php -r 'if (hash_file("sha384", "/tmp/composer-setup.php") !== trim(file_get_contents("/tmp/composer-setup.sig"))) { fwrite(STDERR, "composer installer: wrong checksum\n"); exit(1); }' \
  && php /tmp/composer-setup.php --install-dir=/usr/local/bin --filename=composer \
  && rm /tmp/composer-setup.php /tmp/composer-setup.sig

WORKDIR /var/www/exment
