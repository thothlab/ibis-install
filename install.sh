#!/bin/bash
# ibis: установка среды DEMO или LIVE прямо на этой VPS, под root.
#
#   curl -fsSL <адрес install.sh> | bash -s -- demo|live ПОДДОМЕН
#
# Ключ ssh этой VPS (только чтение) -> вы добавляете его в Deploy keys закрытого репозитория ->
# клон кода /opt/ai-trading-src -> установщик vps-install --local из клона. Повтор безопасен:
# ключ не пересоздаётся, клон обновляется до main, стоящая среда обновляется (поддомен можно не
# указывать). Дальше среду обновляет команда ai-trading-update demo|live.
#
# IBIS_REPO - адрес репозитория для git по ssh, IBIS_REF - ветка (по умолчанию main). GitHub - через
# ssh.github.com:443: порт 22 до github.com закрывают провайдеры, 443 открыт везде, где есть HTTPS.
# Копия файла - install.sh публичного репозитория установки: правка здесь -> копия туда.

# Всё в функции: bash читает скрипт из конвейера curl кусками, и команда, читающая stdin,
# съела бы его хвост. Функцию bash дочитывает целиком до запуска.
main() {
	set -euo pipefail
	local repo=${IBIS_REPO:-ssh://git@ssh.github.com:443/thothlab/ibis.git}
	local ref=${IBIS_REF:-main}
	local env=${1:-} domain=${2:-}
	local src=/opt/ai-trading-src
	local key=/root/.ssh/ai-trading-deploy
	local known=/root/.ssh/known_hosts
	case "$env" in
	demo | live) ;;
	*)
		echo "запуск: ... | bash -s -- demo|live ПОДДОМЕН" >&2
		exit 2
		;;
	esac
	if [ "$(id -u)" != 0 ]; then
		echo "нужен root: войдите как root (sudo -i) и повторите" >&2
		exit 1
	fi

	if ! command -v git >/dev/null || ! dpkg -s python3-venv >/dev/null 2>&1; then
		echo "Пакеты git и python3-venv"
		DEBIAN_FRONTEND=noninteractive apt-get update -qq </dev/null
		DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git python3-venv </dev/null
	fi

	install -d -m 700 /root/.ssh
	# Ключ уже добавлен в Deploy keys: новый оставил бы VPS без доступа.
	if [ ! -e "$key" ]; then
		ssh-keygen -q -t ed25519 -N "" -C "ibis-deploy@$(hostname)" -f "$key" </dev/null
	fi
	# Имя хоста в known_hosts; ssh.github.com:443 несёт те же ключи, что github.com.
	local known_name=
	case "$repo" in
	git@github.com:*) known_name=github.com ;;
	ssh://git@ssh.github.com:443/*) known_name="[ssh.github.com]:443" ;;
	esac
	# Ключи хоста GitHub - из его API по HTTPS, а не «поверить первому ответу».
	if [ -n "$known_name" ] && ! ssh-keygen -F "$known_name" -f "$known" >/dev/null 2>&1; then
		if command -v curl >/dev/null; then
			curl -fsSL https://api.github.com/meta </dev/null | python3 -c \
				'import json, sys; print("\n".join(sys.argv[1] + " " + k for k in json.load(sys.stdin)["ssh_keys"]))' \
				"$known_name" >>"$known" || echo "ключи хоста GitHub не получены: ssh примет первый ответ"
		fi
	fi
	export GIT_SSH_COMMAND="ssh -i $key -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"

	local error asked=0
	until error=$(git ls-remote "$repo" HEAD 2>&1 </dev/null >/dev/null); do
		case "$error" in
		*"Permission denied"* | *"Repository not found"*) ;;
		*)
			# Сеть, а не ключ: ждать добавления ключа бессмысленно.
			echo >&2
			echo "Нет связи с репозиторием $repo:" >&2
			echo "$error" >&2
			echo "Проверьте выход с VPS в интернет и повторите; ключ сохранится." >&2
			exit 1
			;;
		esac
		if [ "$asked" = 0 ]; then
			asked=1
			echo
			echo "Нет доступа к $repo:"
			echo "$error"
			echo "Ключ этой VPS (только чтение):"
			echo
			cat "$key.pub"
			echo
			echo "GitHub: репозиторий -> Settings -> Deploy keys -> Add deploy key; вставьте строку"
			echo "выше, флажок Allow write access не ставьте."
			echo "Жду ключ: доступ проверяется сам раз в 10 секунд (выход - Ctrl-C)."
		fi
		sleep 10
	done
	echo "Доступ к $repo есть"

	if [ -d "$src/.git" ]; then
		git -C "$src" remote set-url origin "$repo"
		git -C "$src" fetch --quiet --prune origin </dev/null
	else
		git clone --quiet --no-checkout "$repo" "$src" </dev/null
	fi
	git -C "$src" config core.sshCommand "$GIT_SSH_COMMAND"
	git -C "$src" checkout --quiet --detach "origin/$ref"
	echo "Код: $(git -C "$src" log -1 --format='%h %s')"

	echo "Окружение установщика $src/.venv (первый раз - несколько минут)"
	[ -x "$src/.venv/bin/python" ] || python3 -m venv "$src/.venv"
	"$src/.venv/bin/pip" install --quiet --upgrade pip </dev/null
	"$src/.venv/bin/pip" install --quiet -e "$src[executor]" </dev/null

	local args=(--local --env "$env")
	if [ -n "$domain" ]; then
		args+=(--domain "$domain")
	fi
	cd "$src"
	# Вопросы установщика (слова для LIVE) - с терминала, а не из конвейера curl.
	exec "$src/.venv/bin/python" -m ai_trading vps-install "${args[@]}" </dev/tty
}

main "$@"
