#!/bin/bash
# A film of the living painting in the real app, made on a test Mac: the workflow "iOS build and
# tests", run by hand with `only` naming one or more of LivingPaintingFilmTests. Two halves:
#
#   film.sh record <simulator> <folder>   stands by while the tests run. A test asks for a recording
#                                         of the simulator's screen with <folder>/<name>.roll (inside:
#                                         the pace its game is played at, 0.0625) and ends it with
#                                         <name>.cut. <name>.rolling and <name>.done tell it that it
#                                         was heard.
#   film.sh print <folder>                turns each recording upright, runs it at life's own pace,
#                                         makes it small and prints it into the log, where it can be
#                                         read back from anywhere: BEGIN-FILM name, base64, END-FILM.
#
# The Mac's own bash (3.2) runs it. It never fails the job.

# A log of twelve million signs is still handed out whole.
LIMIT=9000000

record() {
  local simulator=$1 folder=$2 roll name recorder
  echo "Standing by to film $simulator into $folder"
  while sleep 0.5; do
    for roll in "$folder"/*.roll; do
      [ -e "$roll" ] || continue
      name=${roll%.roll}
      mv "$roll" "$name.pace"
      # An interrupt ends a recording, and what a script starts in the background is deaf to it:
      # perl gives it its hearing back before the recorder takes its place.
      perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV or die' \
        xcrun simctl io "$simulator" recordVideo --codec=h264 --mask=ignored --force "$name.mov" > "$name.log" 2>&1 &
      recorder=$!
      # It says so when the first picture is in.
      for _ in $(seq 400); do
        grep -q "Recording started" "$name.log" && break
        kill -0 "$recorder" 2> /dev/null || break
        sleep 0.2
      done
      if kill -0 "$recorder" 2> /dev/null; then touch "$name.rolling"; fi
      # Until the test ends it, or the next one asks (this one broke off), or forty minutes are gone.
      for _ in $(seq 12000); do
        [ -e "$name.cut" ] && break
        ls "$folder"/*.roll > /dev/null 2>&1 && break
        kill -0 "$recorder" 2> /dev/null || break
        sleep 0.2
      done
      kill -INT "$recorder" 2> /dev/null
      # The film's last part is written now: that may take a while.
      for _ in $(seq 600); do
        kill -0 "$recorder" 2> /dev/null || break
        sleep 0.2
      done
      kill -9 "$recorder" 2> /dev/null && echo "The recorder of $name had to be stopped by force"
      tr '\n' ' ' < "$name.log"; echo
      touch "$name.done"
    done
  done
}

print() {
  local folder=$1 name film pace most shape turn quality
  # A test that broke off left its recording running.
  for name in "$folder"/*.rolling; do
    [ -e "$name" ] || continue
    name=${name%.rolling}
    [ -e "$name.done" ] || touch "$name.cut"
    for _ in $(seq 240); do [ -e "$name.done" ] && break; sleep 0.5; done
  done
  command -v ffmpeg > /dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install ffmpeg > /dev/null 2>&1 || echo "No ffmpeg"
  for film in "$folder"/*.mov; do
    [ -e "$film" ] || { echo "No film was made"; return; }
    name=${film%.mov}
    pace=$(cat "$name.pace")
    echo "$(basename "$film"): $(wc -c < "$film" | tr -d ' ') bytes, played at $pace, $(ffprobe -v error -select_streams v:0 \
      -show_entries stream=codec_name,width,height,nb_frames,duration -of default=nw=1 "$film" | tr '\n' ' ')"
    # The test Mac is busy now and then, and a picture comes late. The scene waits for it (PuppetClock)
    # and goes on by two pictures' time and a little, 2.2 of those the app asks for at this pace
    # (PuppetPace.pictures, step). So the film keeps that much of a late picture's time, and what the
    # Mac needed beyond it is cut out. In ninety thousandths of a second.
    most=$(perl -e '$asked = 120 * $ARGV[0]; $asked = 10 if $asked < 10; printf "%d", 90000 * 2.2 / $asked' "$pace")
    # The simulator records its screen as the phone stands upright; held on its side, the scene's
    # top is at the phone's right.
    shape=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$film")
    turn="transpose=cclock,"
    [ "${shape%x*}" -gt "${shape#*x}" ] && turn=""
    timing="settb=1/90000,setpts='if(eq(N,0),0,PREV_OUTPTS+min(PTS-PREV_INPTS,$most)*$pace)',fps=60"
    size="scale=1748:-2"
    # A film of a screen that stands upright and keeps its own clock (<name>.upright, the victory
    # scenes): no turn, and every second kept, so her voice can be laid under it afterwards.
    if [ -e "$name.upright" ]; then
      turn=""
      timing="setpts=PTS*$pace,fps=30"
      size="scale=720:-2"
    fi
    # The recording is read once only: a storm's takes two gigabytes, and minutes to read.
    ffmpeg -nostdin -v error -y -i "$film" -an \
      -vf "$timing,${turn}${size}:flags=lanczos,format=yuv420p" \
      -c:v libx264 -preset ultrafast -crf 10 -colorspace bt709 -color_primaries bt709 -color_trc bt709 "$name.life.mp4" || return
    for quality in 22 26 30 35; do
      ffmpeg -nostdin -v error -y -i "$name.life.mp4" \
        -c:v libx264 -preset medium -crf "$quality" -colorspace bt709 -color_primaries bt709 -color_trc bt709 -movflags +faststart "$name.mp4" || return
      [ "$(wc -c < "$name.mp4")" -le "$LIMIT" ] && break
    done
    echo "$(basename "$name").mp4: $(wc -c < "$name.mp4" | tr -d ' ') bytes at quality $quality"
    echo "BEGIN-FILM $(basename "$name").mp4"
    base64 -i "$name.mp4" | fold -w 3000
    echo
    echo "END-FILM"
  done
}

case "$1" in
  record) mkdir -p "$3" && record "$2" "$3" ;;
  print) print "$2" ;;
  *) echo "film.sh record <simulator> <folder> | film.sh print <folder>"; exit 2 ;;
esac
exit 0
