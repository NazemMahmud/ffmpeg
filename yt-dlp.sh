#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./bulk_media_fetch.sh /path/to/links.txt /path/to/output_root
#
# Requirements:
#   - ~/bin/yt-dlp
#   - gallery-dl
#   - ffmpeg
#   - ffprobe
#
# Behavior:
#   - IG posts/carousels/highlights -> gallery-dl
#   - IG reels / YouTube / Facebook / general videos -> ~/bin/yt-dlp
#   - Reuses first empty or missing numbered folder
#   - Flips ALL videos found in a folder
#   - Creates thumbnail PNG for ALL videos found in a folder
#   - Waits randomly 5-7 seconds after each processed URL
#   - Writes success.log and failed.log

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 /path/to/links.txt /path/to/output_root"
  exit 1
fi

LINKS_FILE="$1"
OUTPUT_ROOT="$2"

if [[ ! -f "$LINKS_FILE" ]]; then
  echo "Error: links file not found: $LINKS_FILE"
  exit 1
fi

mkdir -p "$OUTPUT_ROOT"

YT_DLP_BIN="$HOME/bin/yt-dlp"
GALLERY_DL_BIN="$(command -v gallery-dl || true)"
FFMPEG_BIN="$(command -v ffmpeg || true)"
FFPROBE_BIN="$(command -v ffprobe || true)"
AWK_BIN="$(command -v awk || true)"

[[ -x "$YT_DLP_BIN" ]] || { echo "Error: yt-dlp not found at $YT_DLP_BIN"; exit 1; }
[[ -n "$GALLERY_DL_BIN" && -x "$GALLERY_DL_BIN" ]] || { echo "Error: gallery-dl is not installed"; exit 1; }
[[ -n "$FFMPEG_BIN" && -x "$FFMPEG_BIN" ]] || { echo "Error: ffmpeg is not installed"; exit 1; }
[[ -n "$FFPROBE_BIN" && -x "$FFPROBE_BIN" ]] || { echo "Error: ffprobe is not installed"; exit 1; }
[[ -n "$AWK_BIN" && -x "$AWK_BIN" ]] || { echo "Error: awk is required"; exit 1; }

USE_COOKIES=1
COOKIE_BROWSER="chrome"

SUCCESS_LOG="$OUTPUT_ROOT/success.log"
FAILED_LOG="$OUTPUT_ROOT/failed.log"

touch "$SUCCESS_LOG" "$FAILED_LOG"

sleep_random() {
  local delay
  delay=$("$AWK_BIN" -v min=5 -v max=7 'BEGIN{srand(); print min + rand() * (max - min)}')
  printf "Sleeping for %.2f seconds...\n" "$delay"
  sleep "$delay"
}

sanitize_url() {
  local url="$1"

  url="$(printf '%s' "$url" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"

  [[ "$url" == ://* ]] && url="https${url}"
  [[ "$url" == tps://* ]] && url="ht${url}"
  [[ "$url" == tp://* ]] && url="ht${url}"
  [[ "$url" == www.* ]] && url="https://${url}"

  if [[ ! "$url" =~ ^https?:// ]] && [[ "$url" =~ (instagram\.com|facebook\.com|youtube\.com|youtu\.be) ]]; then
    url="https://${url}"
  fi

  printf '%s' "$url"
}

is_supported_url() {
  local url="$1"
  [[ "$url" =~ ^https?:// ]]
}

is_video_file() {
  local file="$1"
  local ext="${file##*.}"
  ext="$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')"

  case "$ext" in
    mp4|mkv|webm|mov|m4v|avi)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

is_image_file() {
  local file="$1"
  local ext="${file##*.}"
  ext="$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')"

  case "$ext" in
    jpg|jpeg|png|webp|bmp|gif)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

is_subtitle_file() {
  local file="$1"
  local ext="${file##*.}"
  ext="$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')"

  case "$ext" in
    srt|vtt|ass|lrc)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

folder_has_useful_media() {
  local dir="$1"
  shopt -s nullglob

  [[ -d "$dir" ]] || return 1

  for f in "$dir"/*; do
    [[ -f "$f" ]] || continue
    if is_video_file "$f" || is_image_file "$f" || is_subtitle_file "$f"; then
      return 0
    fi
  done

  return 1
}

get_next_available_index() {
  local idx=1

  while true; do
    local dir="$OUTPUT_ROOT/$idx"

    if [[ ! -d "$dir" ]]; then
      echo "$idx"
      return 0
    fi

    if ! folder_has_useful_media "$dir"; then
      echo "$idx"
      return 0
    fi

    idx=$((idx + 1))
  done
}

prepare_target_dir() {
  local dir="$1"
  mkdir -p "$dir"
  find "$dir" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
}

has_image_files() {
  local dir="$1"
  shopt -s nullglob

  for f in "$dir"/*; do
    [[ -f "$f" ]] || continue
    if is_image_file "$f"; then
      return 0
    fi
  done

  return 1
}

has_audio_stream() {
  local input_video="$1"
  "$FFPROBE_BIN" -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$input_video" | grep -q '^audio$'
}

get_video_stem() {
  local filepath="$1"
  local filename
  filename="$(basename "$filepath")"
  echo "${filename%.*}"
}

flip_video() {
  local input_video="$1"
  local output_video="$2"

  if has_audio_stream "$input_video"; then
    "$FFMPEG_BIN" -nostdin -y \
      -i "$input_video" \
      -vf "hflip" \
      -c:v libx264 \
      -preset medium \
      -crf 18 \
      -c:a aac \
      -b:a 192k \
      "$output_video"
  else
    "$FFMPEG_BIN" -nostdin -y \
      -i "$input_video" \
      -vf "hflip" \
      -c:v libx264 \
      -preset medium \
      -crf 18 \
      -an \
      "$output_video"
  fi
}

generate_video_thumbnail() {
  local input_video="$1"
  local output_image="$2"

  "$FFMPEG_BIN" -nostdin -y \
    -i "$input_video" \
    -frames:v 1 \
    -q:v 2 \
    "$output_image"
}

process_all_videos_in_folder() {
  local dir="$1"
  local found=1
  shopt -s nullglob

  for video in "$dir"/*; do
    [[ -f "$video" ]] || continue
    if ! is_video_file "$video"; then
      continue
    fi

    found=0

    local stem
    stem="$(get_video_stem "$video")"

    local flipped_video="$dir/flipped_${stem}.mp4"
    local thumb_image="$dir/thumb_${stem}.png"

    echo "Video detected: $(basename "$video")"
    echo "Creating flipped video: $(basename "$flipped_video")"
    flip_video "$video" "$flipped_video"

    echo "Creating thumbnail: $(basename "$thumb_image")"
    generate_video_thumbnail "$video" "$thumb_image"
  done

  return $found
}

is_instagram_url() {
  local url="$1"
  [[ "$url" == *"instagram.com/"* ]]
}

is_instagram_reel_or_video() {
  local url="$1"
  [[ "$url" == *"instagram.com/reel/"* || "$url" == *"instagram.com/reels/"* || "$url" == *"instagram.com/tv/"* ]]
}

is_instagram_highlight() {
  local url="$1"
  [[ "$url" == *"instagram.com/stories/highlights/"* ]]
}

yt_dlp_download() {
  local url="$1"
  local target_dir="$2"

  local -a cmd=(
    "$YT_DLP_BIN"
    --no-playlist
    -f "bestvideo+bestaudio/best"
    --merge-output-format mp4
    --write-subs
    --write-auto-subs
    --sub-langs "all,-live_chat"
    --convert-subs srt
    --write-thumbnail
    --convert-thumbnails png
    -o "$target_dir/original.%(ext)s"
  )

  if [[ "$USE_COOKIES" -eq 1 ]]; then
    cmd+=(--cookies-from-browser "$COOKIE_BROWSER")
  fi

  cmd+=("$url")
  "${cmd[@]}"
}

gallery_dl_instagram_collection() {
  local url="$1"
  local target_dir="$2"

  local -a cmd=(
    "$GALLERY_DL_BIN"
    --directory "$target_dir"
    --filename "original_{num:>02}.{extension}"
  )

  if [[ "$USE_COOKIES" -eq 1 ]]; then
    cmd+=(--cookies-from-browser "$COOKIE_BROWSER")
  fi

  cmd+=("$url")
  "${cmd[@]}"
}

write_success_log() {
  local idx="$1"
  local url="$2"
  printf '[%s] %s\n' "$idx" "$url" >> "$SUCCESS_LOG"
}

write_failed_log() {
  local idx="$1"
  local url="$2"
  local reason="$3"
  printf '[%s] %s | %s\n' "$idx" "$url" "$reason" >> "$FAILED_LOG"
}

download_one() {
  local raw_url="$1"
  local idx="$2"
  local target_dir="$OUTPUT_ROOT/$idx"
  local url

  url="$(sanitize_url "$raw_url")"

  echo "--------------------------------------------------"
  echo "[$idx] Processing: $url"
  echo "[$idx] Target dir: $target_dir"

  if ! is_supported_url "$url"; then
    echo "[$idx] Skipped invalid URL: $raw_url"
    write_failed_log "$idx" "$raw_url" "invalid_or_malformed_url"
    return 1
  fi

  prepare_target_dir "$target_dir"

  if is_instagram_url "$url" && ! is_instagram_reel_or_video "$url"; then
    echo "[$idx] Instagram post/carousel/highlight detected -> using gallery-dl"
    if ! gallery_dl_instagram_collection "$url" "$target_dir"; then
      echo "[$idx] Failed with gallery-dl"
      write_failed_log "$idx" "$url" "gallery-dl_failed"
      return 1
    fi
  else
    echo "[$idx] Video/general media detected -> using yt-dlp"
    if ! yt_dlp_download "$url" "$target_dir"; then
      echo "[$idx] Failed with yt-dlp"
      write_failed_log "$idx" "$url" "yt-dlp_failed"
      return 1
    fi
  fi

  if process_all_videos_in_folder "$target_dir"; then
    echo "[$idx] All videos processed"
    echo "[$idx] Done"
    write_success_log "$idx" "$url"
    return 0
  fi

  if has_image_files "$target_dir"; then
    echo "[$idx] Image post/carousel downloaded."
    echo "[$idx] Done"
    write_success_log "$idx" "$url"
    return 0
  fi

  echo "[$idx] No media files found in folder."
  write_failed_log "$idx" "$url" "no_media_found"
  return 1
}

while IFS= read -r line || [[ -n "$line" ]]; do
  line="$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"

  [[ -z "$line" ]] && continue
  [[ "$line" =~ ^# ]] && continue

  index="$(get_next_available_index)"
  download_one "$line" "$index" || true
  sleep_random
done < "$LINKS_FILE"

echo "All done."
echo "Using yt-dlp binary: $YT_DLP_BIN"
echo "Success log: $SUCCESS_LOG"
echo "Failed log:  $FAILED_LOG"