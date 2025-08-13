#!/bin/bash

WEB_FOLDER="./web"
DB_CONTAINER="drupal_db3"
WEB_CONTAINER="drupal_web3"
DB_NAME="drupal"
DB_USER="root"
DB_PASS="root"
BACKUP_FILE="drupal_backup.sql"

echo "🛑 Stopping and removing old containers & volumes..."
docker-compose down -v

echo "🚀 Starting Docker containers..."
docker-compose up -d

echo "⏳ Waiting for the database to initialize..."
sleep 25  # wait for MariaDB to be ready

# Step 1: Copy Drupal core into web folder if empty
if [ ! -f "$WEB_FOLDER/index.php" ]; then
    echo "📦 Copying Drupal core into $WEB_FOLDER..."
    docker cp $WEB_CONTAINER:/var/www/html/. $WEB_FOLDER
fi

# Step 2: Install Drupal automatically using Drush if not installed
docker exec $WEB_CONTAINER bash -c "\
cd /var/www/html && \
if [ ! -f sites/default/settings.php ]; then \
    composer require drush/drush && \
    vendor/bin/drush site:install standard \
        --db-url=mysql://drupal:drupal@db/drupal \
        --site-name='My Drupal Site' \
        --account-name=admin \
        --account-pass=admin -y; \
else \
    echo 'Drupal already installed, skipping site installation.'; \
fi"

# Step 3: Restore database from backup if empty
TABLE_COUNT=$(docker exec $DB_CONTAINER sh -c "mysql -u$DB_USER -p$DB_PASS -N -e 'SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=\"$DB_NAME\";'")
if [ "$TABLE_COUNT" -eq 0 ]; then
    if [ -f "$BACKUP_FILE" ]; then
        echo "📥 Restoring database from backup..."
        docker cp "$BACKUP_FILE" $DB_CONTAINER:/tmp/backup.sql
        docker exec $DB_CONTAINER sh -c "mysql -u$DB_USER -p$DB_PASS $DB_NAME < /tmp/backup.sql"
        echo "✅ Database restore complete."
    else
        echo "⚠️ Backup file $BACKUP_FILE not found, skipping restore."
    fi
else
    echo "✅ Database already has tables, skipping restore."
fi

# Step 4: Set permissions for settings.php if it exists
if [ -f "$WEB_FOLDER/sites/default/settings.php" ]; then
    echo "🔧 Setting permissions for settings.php..."
    docker exec $WEB_CONTAINER bash -c "\
chmod 664 sites/default/settings.php && \
chown www-data:www-data sites/default/settings.php"
else
    echo "⚠️ settings.php not found — skipping permissions."
fi

echo "🎉 Setup complete! Open your browser at: http://localhost:8000"
