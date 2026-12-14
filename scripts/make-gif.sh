#!/usr/bin/env bash
# Turns a screen recording into a small, cropped GIF for the website and README.
#
#   scripts/make-gif.sh INPUT.mov --sheet                 look at the video first (contact sheet)
#   scripts/make-gif.sh INPUT.mov --start 2 --duration 8 --out site/images/recording.gif
#
# Options
#   --sheet           only write a contact sheet PNG (one frame every 2 s), to pick start and duration
#   --cut S:D         keep D seconds starting at S; repeat it to join several pieces into one clip
#                     (this replaces --start and --duration)
#   --start S         seconds to skip at the start (default 0)
#   --duration D      seconds to keep (default 10)
#   --crop WHAT       notch (default: the open notch, centered at the top), none, or W:H:X:Y in pixels
#   --speed S         play it S times faster (default 1), to cut slow typing or waiting
#   --blur W:H:X:Y    blur a region (pixels of the original video), applied before cropping; can be repeated.
#                     Use it to hide a path or name that is visible in the recording
#   --width N         width of the GIF in pixels (default 800)
#   --fps N           frames per second (default 12)
#   --out PATH        where to write it (default site/images/<input name>.gif)
set -euo pipefail

command -v ffmpeg >/dev/null || { echo "ffmpeg is needed: brew install ffmpeg" >&2; exit 1; }
[ $# -ge 1 ] || { sed -n '2,16p' "$0"; exit 1; }

input="$1"; shift
start=0; duration=10; crop=notch; width=800; fps=12; out=""; sheet=0; speed=1; blurs=(); cuts=()
while [ $# -gt 0 ]; do
  case "$1" in
    --sheet) sheet=1 ;;
    --cut) cuts+=("$2"); shift ;;
    --start) start="$2"; shift ;;
    --duration) duration="$2"; shift ;;
    --crop) crop="$2"; shift ;;
    --speed) speed="$2"; shift ;;
    --blur) blurs+=("$2"); shift ;;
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

workdir="$(mktemp -d)"
cleanup() { rm -rf "$workdir"; [ -z "${pal:-}" ] || rm -f "$pal"; }
trap cleanup EXIT

# Join several pieces of the recording into one temporary video, then treat that as the input.
if [ ${#cuts[@]} -gt 0 ]; then
  : > "$workdir/list.txt"; i=0; total=0
  for piece in "${cuts[@]}"; do
    IFS=: read -r cs cd <<<"$piece"
    ffmpeg -v error -y -ss "$cs" -t "$cd" -i "$input" -an -c:v libx264 -crf 14 -preset veryfast -pix_fmt yuv420p -r 60 "$workdir/part$i.mp4"
    echo "file '$workdir/part$i.mp4'" >> "$workdir/list.txt"
    total=$(awk -v a="$total" -v b="$cd" 'BEGIN{print a+b}')
    i=$((i + 1))
  done
  ffmpeg -v error -y -f concat -safe 0 -i "$workdir/list.txt" -c copy "$workdir/joined.mp4"
  input="$workdir/joined.mp4"; start=0; duration="$total"
fi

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

# Build one filter graph: speed, optional blurs, crop, frame rate, size.
graph="[0:v]setpts=PTS/${speed}"
n=0
for region in "${blurs[@]+"${blurs[@]}"}"; do
  IFS=: read -r bw bh bx by <<<"$region"
  graph="${graph},split[base${n}][part${n}];[part${n}]crop=${bw}:${bh}:${bx}:${by},boxblur=10:4[blur${n}];[base${n}][blur${n}]overlay=${bx}:${by}"
  n=$((n + 1))
done
graph="${graph},${cropfilter}fps=${fps},scale=${width}:-1:flags=lanczos"
pal="$(mktemp -t gifpal).png"
ffmpeg -v error -y -ss "$start" -t "$duration" -i "$input" -filter_complex "${graph},palettegen=max_colors=96" "$pal"
ffmpeg -v error -y -ss "$start" -t "$duration" -i "$input" -i "$pal" \
  -filter_complex "${graph}[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=4" "$out"

bytes=$(wc -c < "$out" | tr -d ' ')
echo "wrote $out ($(( bytes / 1024 )) KB)"
[ "$bytes" -le 2097152 ] || echo "that is over 2 MB; try --width 640, --fps 10 or a shorter --duration" >&2
