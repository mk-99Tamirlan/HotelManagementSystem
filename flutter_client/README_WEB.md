# HotelManagementSystem / Flutter Web

Для запуска нужны Flutter SDK и Chrome. Visual Studio C++, Android SDK и права администратора не требуются.

1. Распакуйте `flutter_client` в каталог существующего HotelManagementSystem (можно и в отдельную папку).
2. Убедитесь, что Laravel работает на `http://localhost:8080/api/v1/health`.
3. Из каталога `flutter_client` выполните в PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup_web.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\run_web.ps1
```

Flutter откроет Chrome на `http://localhost:5173`. Не заменяйте `localhost` на `127.0.0.1`: cookie привязаны к имени узла. Вход осуществляется существующими учётными данными Laravel. Для входа администратора используйте `admin@hotel.test` и действующий пароль. Не передавайте пароль в чат или исходный код.

## Архитектура

Нативный транспорт сохранён в `lib/api_native.dart`, браузерный транспорт в `lib/api_web.dart`, выбор через условный экспорт `lib/api.dart`. Браузер сам управляет сессионной HttpOnly cookie. Клиент получает CSRF cookie с `/sanctum/csrf-cookie`, декодирует `XSRF-TOKEN` и передаёт его в `X-XSRF-TOKEN` при изменяющих запросах. `BrowserClient.withCredentials` включён. Веб-клиент запрещает разные имена узла и схемы между страницей и API. Origin и Referer определяет браузер. Прежний веб-интерфейс и база не изменяются. Сессии вкладок в одном профиле браузера могут быть общими, так как cookie не разделяются по портам.

В исходной конфигурации Compose уже предусмотрены `http://localhost:5173` в CORS_ORIGINS и `localhost:5173` в SANCTUM_STATEFUL_DOMAINS. Сценарий запуска проверяет доступность API и заголовки CORS. При ошибке не отключайте безопасность Chrome и не пересоздавайте контейнеры. Пришлите диагностическое сообщение, не содержимое .env.

## Проверка

`setup_web.ps1` генерирует только web runner, загружает зависимости, выполняет анализ и имеющиеся нативные тесты API. Они не являются доказательством работы браузерной авторизации. Для проверки web сборки выполните `flutter build web` после setup. В браузере проверьте вход, загрузку номеров и бронирований, выход. Записывающие операции выполняйте только на учебных данных. Flutter SDK в среде подготовки архива отсутствовал: сборка и browser smoke test не выполнены. Загрузка экспортов по-прежнему выполняется в прежнем веб-интерфейсе.
