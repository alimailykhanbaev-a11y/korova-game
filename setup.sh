#!/bin/bash
# Скачивает/обновляет оба репо: игру (эта папка) и Blender-модели (рядом). Запуск: ./setup.sh
set -e
cd "$(dirname "$0")"
GAME_DIR="$(pwd)"
BL_DIR="$(dirname "$GAME_DIR")/Blender"
BL_SSH="git@github.com:alimailykhanbaev-a11y/blender.git"
BL_HTTPS="https://github.com/alimailykhanbaev-a11y/blender.git"

echo "== Игра: git pull"
git pull --ff-only origin main || echo "! не получилось обновить игру (есть свои правки?) — смотри git status"

if [ -d "$BL_DIR/.git" ]; then
  echo "== Blender-репо уже есть: git pull ($BL_DIR)"
  git -C "$BL_DIR" pull --ff-only origin main || echo "! не получилось обновить blender"
else
  echo "== Клонирую Blender-репо в $BL_DIR"
  git clone "$BL_SSH" "$BL_DIR" || git clone "$BL_HTTPS" "$BL_DIR" || {
    echo "! Не вышло скачать: репо приватные, нужен вход в GitHub (аккаунт alimailykhanbaev-a11y): gh auth login или SSH-ключ."; exit 1; }
fi

echo "== Готово. Игра: $GAME_DIR"
echo "   Blender-модели: $BL_DIR (козёл: $BL_DIR/проекты/korova/goat)"
echo "   Дальше читай README.md, CLAUDE.md, «ПРОДОЛЖИТЬ — Вершина.md»."
