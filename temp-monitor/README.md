# Температурний монітор для MacBook Pro 13" 2017 (Intel)

Програма в рядку меню: кожні 10 с читає датчики SMC напряму через IOKit (без sudo)
і показує «🌡 62°C». Колір: зелений < 70 °C, жовтий 70–85 °C, червоний > 85 °C.

* Меню: CPU, GPU, батарея, вентилятор, максимум за сьогодні, «Відкрити лог», «Вийти».
* Сповіщення, якщо CPU > 90 °C довше 1 хв (повтор не частіше ніж раз на 10 хв).
* Лог: `logs/temp-РРРР-ММ-ДД.csv` (час, CPU °C, GPU °C, вентилятор RPM), новий файл щодня,
  файли старші за 30 днів видаляються автоматично.
* `powermetrics` використовується лише як запасний варіант, якщо SMC недоступний
  (і лише якщо sudo дозволено без пароля; програма сама нічого не налаштовує).

## Встановлення та запуск

```bash
cd ~/agent/temp-monitor
./install.sh
```

Скрипт збирає програму (`swiftc` з Command Line Tools; якщо їх немає, відкриється
вікно встановлення від Apple, sudo не потрібен), реєструє LaunchAgent і запускає програму.
Після цього вона стартуватиме сама при кожному вході в систему.

Перевірити показники в терміналі:

```bash
~/agent/temp-monitor/TempMonitor.app/Contents/MacOS/TempMonitor --once   # поточні значення
~/agent/temp-monitor/TempMonitor.app/Contents/MacOS/TempMonitor --dump   # усі ключі SMC (T*/F*)
```

## Зупинка

* Меню → **Вийти**. Програма не перезапуститься до наступного входу в систему.
* Або в терміналі: `launchctl bootout gui/$(id -u)/ua.agent.tempmonitor`

Знову запустити: `launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/ua.agent.tempmonitor.plist`
(або, якщо агент уже завантажений: `launchctl kickstart gui/$(id -u)/ua.agent.tempmonitor`).

## Видалення

```bash
~/agent/temp-monitor/uninstall.sh         # прибрати автозапуск, залишити логи
~/agent/temp-monitor/uninstall.sh --all   # видалити все, разом із папкою
```

## Файли

| Файл | Призначення |
|---|---|
| `Sources/main.swift` | код програми |
| `build.sh` / `install.sh` / `uninstall.sh` | збирання, встановлення, видалення |
| `Info.plist` | опис програми (без іконки в Dock) |
| `LaunchAgent.template.plist` → `ua.agent.tempmonitor.plist` | автозапуск; копія лежить у `~/Library/LaunchAgents`, бо macOS читає агенти лише звідти |
| `logs/` | CSV-логи, `stdout.log`, `stderr.log` |

Якщо сповіщення не з'являються: Системні параметри → Сповіщення → «TempMonitor» → дозволити.
Перевірити можна пунктом меню «Тестове сповіщення».
