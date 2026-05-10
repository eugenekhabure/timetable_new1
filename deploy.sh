#!/bin/bash

# DigitalOcean Ubuntu 22.04 Deployment Script for Timetable SaaS

echo "🚀 Starting Timetable SaaS Deployment..."
echo "=========================================="

# Update system
echo "📦 Updating system packages..."
sudo apt update && sudo apt upgrade -y

# Install PHP and extensions
echo "📦 Installing PHP and extensions..."
sudo apt install -y php8.2 php8.2-cli php8.2-common php8.2-mysql \
php8.2-zip php8.2-gd php8.2-mbstring php8.2-curl php8.2-xml \
php8.2-bcmath php8.2-sqlite3 nginx mysql-server supervisor

# Install Composer
echo "📦 Installing Composer..."
curl -sS https://getcomposer.org/installer | php
sudo mv composer.phar /usr/local/bin/composer

# Install Node.js
echo "📦 Installing Node.js..."
curl -fsSL https://deb.nodesource.com/setup_18.x | sudo bash -
sudo apt install -y nodejs

# Clone or copy project
echo "📁 Setting up project..."
cd /var/www
sudo git clone https://github.com/yourusername/timetable-saas.git
# OR if you're uploading manually:
# sudo mkdir -p /var/www/timetable-saas
# Then upload files via SCP

cd timetable-saas

# Install dependencies
echo "📦 Installing Composer dependencies..."
composer install --optimize-autoloader --no-dev

echo "📦 Installing NPM dependencies..."
npm install && npm run build

# Setup environment
echo "⚙️ Configuring environment..."
cp .env.example .env
php artisan key:generate

# Setup database
echo "🗄️ Setting up database..."
sudo mysql -u root << EOF
CREATE DATABASE IF NOT EXISTS timetable_saas;
CREATE USER IF NOT EXISTS 'timetable_user'@'localhost' IDENTIFIED BY 'StrongPassword123!';
GRANT ALL PRIVILEGES ON timetable_saas.* TO 'timetable_user'@'localhost';
FLUSH PRIVILEGES;
EOF

# Update .env
echo "⚙️ Updating .env file..."
sed -i 's/DB_DATABASE=.*/DB_DATABASE=timetable_saas/' .env
sed -i 's/DB_USERNAME=.*/DB_USERNAME=timetable_user/' .env
sed -i 's/DB_PASSWORD=.*/DB_PASSWORD=StrongPassword123!/' .env

# Run migrations
echo "🗄️ Running migrations..."
php artisan migrate --force

# Set permissions
echo "🔐 Setting permissions..."
sudo chown -R www-data:www-data /var/www/timetable-saas
sudo chmod -R 775 storage bootstrap/cache

# Configure Nginx
echo "🌐 Configuring Nginx..."
sudo cat > /etc/nginx/sites-available/timetable-saas << 'EOF'
server {
    listen 80;
    server_name _;
    root /var/www/timetable-saas/public;
    index index.php;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/var/run/php/php8.2-fpm.sock;
    }
}
EOF

sudo ln -sf /etc/nginx/sites-available/timetable-saas /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo systemctl restart nginx

# Setup queue worker
echo "⚙️ Setting up queue worker..."
sudo cat > /etc/supervisor/conf.d/timetable-worker.conf << 'EOF'
[program:timetable-worker]
process_name=%(program_name)s_%(process_num)02d
command=php /var/www/timetable-saas/artisan queue:work --sleep=3 --tries=3
autostart=true
autorestart=true
user=www-data
numprocs=2
EOF

sudo supervisorctl reread
sudo supervisorctl update

# Setup cron for backups
echo "⏰ Setting up backup cron..."
echo "0 2 * * * php /var/www/timetable-saas/artisan backup:run" | sudo tee /etc/cron.d/timetable-backup

echo "✅ Deployment Complete!"
echo "🌐 Visit http://$(curl -s ifconfig.me) to access your system"
echo ""
echo "📝 Next steps:"
echo "1. Create admin user: php artisan tinker"
echo "2. Then: App\Models\User::create(['name'=>'Admin','email'=>'admin@school.com','password'=>bcrypt('password'),'role'=>'super_admin'])"
echo "3. Login at /login"