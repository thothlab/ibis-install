# ibis-install

Скрипт установки среды ibis (DEMO или LIVE) прямо на VPS. Кода харнесса здесь нет: он в закрытом репозитории, и VPS получает к нему доступ своим ключом ssh только на чтение.

## Установка

На VPS с Ubuntu 24.04, под `root`:

```bash
curl -fsSL https://raw.githubusercontent.com/thothlab/ibis-install/main/install.sh | bash -s -- demo ПОДДОМЕН
```

Что делает скрипт:

1. Ставит `git` и `python3-venv`, если их нет.
2. Создаёт ключ ssh этой VPS `/root/.ssh/ai-trading-deploy`. Если ключ уже есть, он не пересоздаётся.
3. Берёт ключи хоста `github.com` из `https://api.github.com/meta`.
4. Печатает открытый ключ и ждёт. Добавьте ключ в закрытый репозиторий кода: Settings -> Deploy keys -> Add deploy key, флажок Allow write access не ставьте. Затем нажмите Enter.
5. Клонирует код в `/opt/ai-trading-src` и запускает установщик `vps-install --local`.

Повтор безопасен: ключ остаётся прежним, клон и стоящая среда обновляются. Поддомен при обновлении можно не указывать.

## Обновление

```bash
ai-trading-update demo
```

Команду кладёт на VPS установка. Пока идёт торговля (работающие запуски, позиции, ордера, маркет-мейкинг), обновление не начинается.

## Переменные

- `IBIS_REPO` - адрес репозитория кода для git по ssh, по умолчанию `git@github.com:thothlab/ibis.git`.
- `IBIS_REF` - ветка, по умолчанию `main`.

`install.sh` - копия `deploy/vps/bootstrap.sh` закрытого репозитория. Правится он там, сюда кладётся копия.
