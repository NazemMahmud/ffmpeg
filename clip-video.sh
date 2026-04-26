#!/bin/bash

echo "🎬 FFmpeg Video Clipper"
echo "------------------------"

# Ask for file path
read -p "📁 File path: " INPUT

# Check if file exists
if [ ! -f "$INPUT" ]; then
  echo "❌ File not found!"
  exit 1
fi

# Ask if user wants to clip
read -p "✂️  Clip video? (y/n): " CONFIRM

if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
  echo "❌ Operation cancelled."
  exit 0
fi

# Ask for start and end time
read -p "⏱️  Start time (HH:MM:SS): " START
read -p "⏱️  End time   (HH:MM:SS): " END

# Extract directory, filename, extension
DIR=$(dirname "$INPUT")
FILENAME=$(basename -- "$INPUT")
NAME="${FILENAME%.*}"
EXT="${FILENAME##*.}"

# Generate timestamp: YYYY-MM-DD-HH-MM-SS
TIMESTAMP=$(date +"%Y-%m-%d-%H-%M-%S")

# Output path
OUTPUT="${DIR}/${NAME}-output-clipped-${TIMESTAMP}.${EXT}"

echo "🚀 Processing..."
echo "📦 Output: $OUTPUT"

# Run ffmpeg (fast, no re-encode)
ffmpeg -ss "$START" -to "$END" -i "$INPUT" \
-c:v libx264 -preset veryfast -crf 18 \
-c:a aac -b:a 192k \
-movflags +faststart \
"$OUTPUT"

# Result
if [ $? -eq 0 ]; then
  echo "✅ Done! Saved as: $OUTPUT"
else
  echo "❌ Error occurred during clipping"
fi