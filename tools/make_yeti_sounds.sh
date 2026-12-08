#!/bin/bash
# Звуки йети из рыков тролля (Darsycho, OpenGameArt, CC0). Запуск из KorovaGame/assets/sounds.
F=~/.vmontage/ffmpeg
S=troll_src
mkdir -p yeti
far="asetrate=44100*0.8,aresample=44100,highpass=f=35,lowshelf=g=5:f=140,afade=t=in:d=0.03,areverse,afade=t=in:d=0.2,areverse,apad=pad_dur=2.2,aecho=0.85:0.75:430|1060|1720:0.32|0.18|0.09,alimiter=limit=0.9,pan=mono|c0=0.5*c0+0.5*c1"
near="asetrate=44100*0.86,aresample=44100,highpass=f=40,lowshelf=g=4:f=150,afade=t=in:d=0.02,areverse,afade=t=in:d=0.15,areverse,alimiter=limit=0.92,pan=mono|c0=0.5*c0+0.5*c1"
i=0
while read f a b; do
  i=$((i+1)); n=$(printf "%02d" $i)
  if [ $i -le 11 ]; then
    $F -y -loglevel error -ss $a -to $b -i $S/$f -af "$far" -c:a libvorbis -q:a 6 yeti/far_$n.ogg
    $F -y -loglevel error -ss $a -to $b -i $S/$f -af "$near" -c:a libvorbis -q:a 6 yeti/near_$n.ogg
  elif [ $i -eq 12 ]; then
    $F -y -loglevel error -ss $a -to $b -i $S/$f -af "$near" -c:a libvorbis -q:a 6 yeti/run_12.ogg
  else
    $F -y -loglevel error -ss $a -to $b -i $S/$f -af "$near" -c:a libvorbis -q:a 6 yeti/walk_$n.ogg
  fi
done <<EOF
troll-roars.ogg 0 1.17
troll-roars.ogg 1.86 2.96
troll-roars.ogg 3.55 4.8
troll-roars.ogg 5.34 6.45
troll-roars.ogg 7.0 8.75
troll-roars.ogg 9.35 10.36
scrapped-troll-sounds.ogg 0 1.27
scrapped-troll-sounds.ogg 1.6 3.75
scrapped-troll-sounds.ogg 4.1 5.39
scrapped-troll-sounds.ogg 5.77 7.7
scrapped-troll-sounds.ogg 8.19 9.41
troll-idle-noises.ogg 0 3.6
troll-idle-noises.ogg 3.88 6.58
troll-idle-noises.ogg 6.86 8.5
troll-idle-noises.ogg 8.75 21.24
EOF
# бег: 15-й по кругу, ускорен в 1,35 раза (тон тот же). Стык: последние 0,6 с плавно переходят в начало.
$F -y -loglevel error -ss 8.75 -to 21.24 -i $S/troll-idle-noises.ogg \
  -filter_complex "asetrate=44100*0.86,aresample=44100,atempo=1.35,highpass=f=40,lowshelf=g=4:f=150,pan=mono|c0=0.5*c0+0.5*c1,asplit[a][b];[b]atrim=0:0.6,asetpts=PTS-STARTPTS[head];[a]atrim=start=0.6,asetpts=PTS-STARTPTS[body];[body][head]acrossfade=d=0.6:c1=tri:c2=tri" \
  -c:a libvorbis -q:a 6 yeti/run_loop.ogg
ls yeti
