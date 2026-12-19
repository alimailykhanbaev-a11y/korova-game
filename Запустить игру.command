#!/bin/bash
cd "$(dirname "$0")"
for G in "$HOME/Applications/Godot.app" "/Applications/Godot.app" "$HOME/Downloads/godot472/Godot.app"; do
  if [ -x "$G/Contents/MacOS/Godot" ]; then
    exec "$G/Contents/MacOS/Godot" --path .
  fi
done
echo "Не нашёл Godot. Установите Godot 4.7 в папку Программы (Applications)."
read -p "Нажмите Enter, чтобы закрыть..."
