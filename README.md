# Yandex Killer

Скрипт для **полного удаления всего, что связано с Яндексом**, на Windows 10/11.
Сохраняет **Яндекс.Музыку** (защищена whitelist'ом).

> ⚠️ Запускать только от имени администратора. Действие необратимо. Перед запуском желательно создать точку восстановления системы.

## Что удаляется

- Все процессы Яндекса (Браузер, Диск, Punto Switcher, и т. д.)
- Установленные программы — через их штатные uninstaller'ы (тихий режим)
- Папки в `Program Files`, `Program Files (x86)`, `ProgramData`, `AppData\Local`, `AppData\Roaming`, `AppData\LocalLow`
- Ярлыки `.lnk` / `.url` на рабочих столах и в меню «Пуск»
- Записи автозагрузки в реестре (Run/RunOnce, HKCU + HKLM + WOW6432Node)
- Ключи реестра `HKCU\Software\Yandex*`, `HKLM\Software\Yandex*` и WOW6432Node
- Запланированные задачи (`Task Scheduler`)
- Службы Windows
- Записи Yandex в `hosts` (с резервной копией)
- Пути с Yandex в переменной `PATH` (Machine + User)

## Что сохраняется

Всё, что содержит подстроки `music` или `музык` (без учёта регистра):
- `YandexMusic.exe`, `Yandex Music`, «Яндекс Музыка» — папки, процессы, ключи реестра, ярлыки, службы.

## Использование

1. Скачай или клонируй репозиторий:
   ```powershell
   git clone https://github.com/setmpp/yandex-killer.git
   cd yandex-killer
   ```
2. Сначала прогони **DryRun** — ничего не удалит, только покажет, что было бы снесено:
   ```
   Run-DryRun.bat
   ```
   Двойной клик → согласиться с UAC. Прокрути вверх и убедись, что всё, связанное с Яндекс.Музыкой, помечено `[~] Сохранено`.

3. Если результат устраивает — запусти боевой режим:
   ```
   Run.bat
   ```
   Введи `YES` для подтверждения. После завершения — **перезагрузить ПК**.

### Параметры скрипта

```powershell
# Прямой запуск (от имени администратора)
powershell -ExecutionPolicy Bypass -File .\YandexKiller.ps1

# Без подтверждения
powershell -ExecutionPolicy Bypass -File .\YandexKiller.ps1 -NoConfirm

# Тестовый прогон
powershell -ExecutionPolicy Bypass -File .\YandexKiller.ps1 -DryRun -NoConfirm
```

## Кастомизация whitelist

Если у тебя нестандартное имя или путь Яндекс.Музыки — открой `YandexKiller.ps1` и добавь подстроку в массив `$Whitelist`:

```powershell
$Whitelist = @(
    'music',
    'музык',
    'твоя_подстрока'
)
```

## Требования

- Windows 10 / 11
- Windows PowerShell 5.1+ (есть из коробки)
- Права администратора

## Дисклеймер

Скрипт предоставляется **как есть**, без гарантий. Автор не несёт ответственности за потерю данных или сбои системы. Используешь на свой страх и риск.
