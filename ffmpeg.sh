#!/usr/bin/env bash

set -euo pipefail

read -r -p "input file path full (C:/<folder1>/<folder2>/file.mp4): " input_path
read -r -p "flip(y/n): " flip_input

flip_input_lc="$(printf '%s' "$flip_input" | tr '[:upper:]' '[:lower:]')"

flip_filter=""
if [[ "$flip_input_lc" == "y" || "$flip_input_lc" == "yes" ]]; then
  read -r -p "flip-side(h/v): " flip_side
  flip_side_lc="$(printf '%s' "$flip_side" | tr '[:upper:]' '[:lower:]')"

  case "$flip_side_lc" in
    h|horizontal)
      flip_filter="hflip"
      ;;
    v|vertical)
      flip_filter="vflip"
      ;;
    *)
      echo "Invalid flip-side. Use h/horizontal or v/vertical."
      exit 1
      ;;
  esac
fi

read -r -p "reverse(y/n): " reverse_input
reverse_input_lc="$(printf '%s' "$reverse_input" | tr '[:upper:]' '[:lower:]')"

if [[ ! -f "$input_path" ]]; then
  echo "Input file not found: $input_path"
  exit 1
fi

input_dir="$(dirname "$input_path")"
input_filename="$(basename "$input_path")"
input_name="${input_filename%.*}"
input_ext="${input_filename##*.}"
output_path="${input_dir}/${input_name}-out-last.${input_ext}"

video_filters=()

# Operation flow: remove metadata --> flip(if y) --> reverse(if y)
if [[ -n "$flip_filter" ]]; then
  video_filters+=("$flip_filter")
fi

if [[ "$reverse_input_lc" == "y" || "$reverse_input_lc" == "yes" ]]; then
  video_filters+=("reverse")
fi

vf_arg=""
if [[ ${#video_filters[@]} -gt 0 ]]; then
  IFS=,
  vf_arg="${video_filters[*]}"
  unset IFS
fi

echo "Input : $input_path"
echo "Output: $output_path"

if [[ -n "$vf_arg" ]]; then
  ffmpeg -y -i "$input_path" \
    -map 0:v:0 -map '0:a?' \
    -vf "$vf_arg" \
    -map_metadata -1 \
    -map_chapters -1 \
    -c:v libx264 -crf 18 -preset medium \
    -c:a copy \
    "$output_path"
else
  ffmpeg -y -i "$input_path" \
    -map 0:v:0 -map '0:a?' \
    -map_metadata -1 \
    -map_chapters -1 \
    -c copy \
    "$output_path"
fi

echo "Done: $output_path"