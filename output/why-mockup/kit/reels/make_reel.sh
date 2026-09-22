#!/bin/bash
# 사용: ./make_reel.sh 4    → out/WHY04_reels.mp4 (영상+효과음+BGM), out/WHY04_silent.mp4, out/WHY04_cover.jpg
set -e; cd "$(dirname "$0")"; N=$1; P=$(printf %02d $N)
python3 episodes.py
python3 render_reel.py video $N
D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 out/WHY${P}_silent.mp4)
python3 music.py $N $D 0.9
python3 sfx.py $N $D 0.9
ffmpeg -loglevel error -y -i out/WHY${P}_silent.mp4 -i out/sfx$N.wav -c:v copy -af loudnorm=I=-15:TP=-1.5:LRA=9 -ar 44100 -c:a aac -b:a 192k -shortest out/WHY${P}_reels.mp4
ffmpeg -loglevel error -y -ss 0.5 -i out/WHY${P}_silent.mp4 -frames:v 1 -q:v 2 out/WHY${P}_cover.jpg
echo "완성: out/WHY${P}_reels.mp4"
