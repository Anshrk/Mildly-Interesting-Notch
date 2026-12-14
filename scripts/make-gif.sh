#!/usr/bin/env bash
# Turns a screen recording into a small, cropped GIF for the website and README.
#
#   scripts/make-gif.sh INPUT.mov --sheet                 look at the video first (contact sheet)
#   scripts/make-gif.sh INPUT.mov --start 2 --duration 8 --out site/images/recording.gif
#
# Options
#   --sheet           only write a contact sheet PNG (one frame every 2 s), to pick start and duration
#   --start S         seconds to skip at the start (default 0)
#   --duration D      seconds to keep (default 10)
#   --crop WHAT       notch (default: the open notch, centered at the top), none, or W:H:X:Y in pixels
#   --width N         width of the GIF in pixels (default 800)
#   --fps N           frames per second (default 12)
#   --out PATH        where to write it (default site/images/<input name>.gif)
set -euo pipefail

command -v ffmpeg >/dev/null || { echo "ffmpeg is needed: brew install ffmpeg" >&2; exit 1; }
[ $# -ge 1 ] || { sed -n '2,16p' "$0"; exit 1; }

input="$1"; shift
start=0; duration=10; crop=notch; width=800; fps=12; out=""; sheet=0
while [ $# -gt 0 ]; do
  case "$1" in
    --sheet) sheet=1 ;;
    --start) start="$2"; shift ;;
    --duration) duration="$2"; shift ;;
    --crop) crop="$2"; shift ;;
    --width) width="$2"; shift ;;
    --fps) fps="$2"; shift ;;
    --out) out="$2"; shift ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
[ -f "$input" ] || { echo "no such file: $input" >&2; exit 1; }

name="$(basename "${input%.*}" | tr ' ' '-' | tr -cd 'A-Za-z0-9._-')"
[ -n "$out" ] || out="$(cd "$(dirname "$0")/.." && pwd)/site/images/$name.gif"
mkdir -p "$(dirname "$out")"

vw=$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of csv=p=0 "$input" | head -1)
vh=$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of csv=p=0 "$input" | head -1)
total=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$input" | head -1)

# The open notch is about 1240 x 400 pixels on a 2940-pixel-wide screen; scale that to this video.
case "$crop" in
  notch)
    cw=$(( vw * 1240 / 2940 )); ch=$(( vw * 400 / 2940 )); cx=$(( (vw - cw) / 2 ))
    cropfilter="crop=${cw}:${ch}:${cx}:0," ;;
  none) cropfilter="" ;;
  *:*:*:*) cropfilter="crop=${crop}," ;;
  *) echo "--crop must be notch, none or W:H:X:Y" >&2; exit 1 ;;
esac

echo "video: ${vw}x${vh}, $(printf '%.1f' "$total") s"

if [ "$sheet" = 1 ]; then
  frames=$(awk -v t="$total" 'BEGIN{printf "%d", (t/2)+1}')
  sheetfile="${out%.gif}-sheet.png"
  ffmpeg -v error -y -i "$input" -vf "fps=1/2,${cropfilter}scale=640:-1,tile=1x${frames}" -frames:v 1 "$sheetfile"
  echo "contact sheet (one frame every 2 s, top is 0 s): $sheetfile"
  exit 0
fi

filters="${cropfilter}fps=${fps},scale=${width}:-1:flags=lanczos"
pal="$(mktemp -t gifpal).png"
trap 'rm -f "$pal"' EXIT
ffmpeg -v error -y -ss "$start" -t "$duration" -i "$input" -vf "${filters},palettegen=max_colors=96" "$pal"
ffmpeg -v error -y -ss "$start" -t "$duration" -i "$input" -i "$pal" \
  -filter_complex "[0:v]${filters}[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=4" "$out"

bytes=$(wc -c < "$out" | tr -d ' ')
echo "wrote $out ($(( bytes / 1024 )) KB)"
[ "$bytes" -le 2097152 ] || echo "that is over 2 MB; try --width 640, --fps 10 or a shorter --duration" >&2
