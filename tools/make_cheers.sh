#!/bin/bash
# Выкрики радости для сценки Царства льда (assets/sounds/cheer/cheer_01..16.ogg): голоса macOS `say`, питч вверх, лёгкое эхо.
# Запуск: tools/make_cheers.sh ; потом Godot --headless --import --path . (чтобы появились .import)
F=~/.vmontage/ffmpeg; D="$(dirname "$0")/../assets/sounds/cheer"; mkdir -p "$D"; T=$(mktemp -d)
V=("Samantha|Yay!|190|1.18" "Daniel|Hooray!|185|1.12" "Karen|Woo hoo!|190|1.15" "Fred|Yeah!|180|1.1" "Kathy|Hey hey hey!|200|1.2" "Junior|Yippee!|190|1.1" "Ralph|Whoa ho ho!|180|1.15" "Flo (Английский (США))|Woo hoo!|190|1.12" "Reed (Английский (США))|Hooray!|185|1.1" "Tessa|Yay yay yay!|200|1.15" "Moira|Yeah!|185|1.15" "Eddy (Английский (США))|Yippee!|195|1.12" "Samantha|Ha ha ha ha!|200|1.2" "Daniel|Ha ha ha!|200|1.1" "Shelley (Английский (США))|Woo hoo hoo!|190|1.18" "Rocko (Английский (США))|Yeah! We did it!|185|1.1")
i=0; for e in "${V[@]}"; do i=$((i+1)); n=$(printf "%02d" $i); IFS='|' read -r v t r p <<< "$e"
  say -v "$v" -r "$r" -o "$T/$n.aiff" "$t"
  $F -y -loglevel error -i "$T/$n.aiff" -af "silenceremove=start_periods=1:start_threshold=-45dB,aresample=44100,asetrate=44100*$p,aresample=44100,highpass=f=150,acompressor=threshold=0.1:ratio=3,loudnorm=I=-16:TP=-2,afade=t=in:d=0.004,aecho=0.8:0.6:45:0.25" -ac 1 -c:a libvorbis -q:a 5 "$D/cheer_$n.ogg"
done
