## Use of cliip-video.sh
1. run command: `bash clip-video.sh`
2. give full file path
3. give `start` and `end` time frame input, one by one, like:
```
If start frame is
1h 2m 30s, that means, start from 01:02:30 (HH:MM:SS)
```

## Use of ffmpeg.sh
It is used for flip and reverse video in order.
1. run command: `bash ffmpeg.sh`
2. give full file path
3. for flip press, y. If `n` is pressed that it won't flip
3.1 flip (h/v): `h` means horizontal ( flip from left to right, 180 degree), `v` means vertical ( top to bottom 180 degree )
4. for reverse: if you press `y`, only then it will reverse from last frame to 1st frame backwards.

## Use of yt-dlp.sh
1. run command: `bash yt-dlp.sh`
2. give it a list of link file in txt, like: (full-file-path/links.txt ). The link can be IG, YT or FB
