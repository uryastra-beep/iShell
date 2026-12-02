#!/bin/sh
# Lock screen camera button: take one photo with the webcam and save it in ~/Imágenes/Camera Roll.
D="$HOME/Imágenes/Camera Roll"; mkdir -p "$D"
OUT="$D/IMG_$(date +%Y%m%d_%H%M%S).jpg"
# ~2 s of frames first so the auto exposure settles (the first test photos came out dark); -update 1 keeps only the last one
ffmpeg -loglevel error -y -f v4l2 -video_size 640x480 -i /dev/video0 -frames:v 60 -update 1 "$OUT" && notify-send -a Camera "Photo saved" "$OUT"
