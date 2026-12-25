СТРАНИЦА ЗАГРУЗКИ

Разместите содержимое этой папки как корень статического сайта.
Кнопка «Download VNNNN for Windows» ведёт на download/Snake_Nest.exe —
этот файл кладут вручную (переименованная windows-сборка dragonruby-publish),
в Git его нет. Рядом по-прежнему собирается архив download/snake_nest_vNNNN.zip.

Каждую сборку архив собирается одной командой из корня репозитория:

    python3 snake-nest-download-root/package_release.py

Скрипт берёт номер из mygame/app/release.rb (CLIENT_VERSION), кладёт
download/snake_nest_vNNNN.zip, удаляет предыдущие архивы и переписывает ссылку
в index.html. В папке всегда ровно один архив — последняя версия.
Тест snake-nest-game-root/tests/download_archive.test.cjs проверяет, что имя
архива совпадает с версией клиента, а кнопка в index.html ведёт на
Snake_Nest.exe и подписана текущей версией.

Не размещайте в архиве секреты и файлы сессий.
Ссылка Play on WEB ведёт на https://www.sn.zevwax.com/ — веб-версия игры
живёт на отдельном адресе sn.zevwax.com.
