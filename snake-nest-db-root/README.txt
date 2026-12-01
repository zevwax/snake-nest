NETLIFY: административная панель
1. Подключите репозиторий к сайту Netlify через Git. Base directory: snake-nest-db-root. netlify.toml автоматически задаёт Publish directory: public и Functions directory: netlify/functions. Build command не нужен.
2. В Site configuration > Environment variables задайте SNAKE_ADMIN_KEY (случайный ключ от 32 символов) и SUPABASE_SERVICE_ROLE_KEY (секретный service_role ключ проекта snake-nest-online). Переменные должны быть доступны для Functions. Никогда не помещайте ключи в файлы сайта или Git.
3. Запустите новый deploy и откройте https://snake-nest-db.netlify.app/. Введите SNAKE_ADMIN_KEY. Ключ не хранится в браузере, сохраняется подписанная HttpOnly cookie.
4. При запросах к Supabase используются серверные функции. Перетаскивание одной папки public в Netlify Drop недостаточно: оно не разворачивает серверные функции.
5. Панель и вход защищены ключом и общей защитой от перебора, но перед реальным использованием с персональными данными рекомендуется отдельный аудит безопасности. График онлайна приблизительный и доступен только с момента включения сбора.
