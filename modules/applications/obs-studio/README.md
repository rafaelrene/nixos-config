# Native demo recording

OBS and FFmpeg are selected by both desktop profiles. Linux also includes
wl-screenrec. macOS already supplies `/usr/sbin/screencapture`.

## OBS

The editable **Recording** profile and scene collection are available on all
three machines. **Full Display** and **Region** share a display with independent
framing. **Window** captures a chosen window. All three share system audio
and a microphone that starts muted. The webcam starts hidden and unselected.
Rebuilds manage audio routing and filter settings while preserving local
device selections, framing, faders and mute states.

The profile records 1080p30 H.264 and stereo AAC in MP4 files under
`~/Videos` on Othinus and `~/Movies` on both Macs. Track 1 is the full mix,
track 2 is the compressed and limited microphone, and track 3 is system
audio with the same automatic ducking heard in the mix.

## Agent capture

On Niri, capture a region in logical desktop coordinates; stop with Ctrl+C or
SIGINT. Keep the app visible and stationary because this captures the region,
including anything covering it. The AMD device below is specific to Othinus.

```sh
wl-screenrec --no-damage --max-fps 30 --codec avc --low-power off \
  --dri-device /dev/dri/by-path/pci-0000:07:00.0-render \
  --bitrate '5 MB' --geometry 'X,Y WIDTHxHEIGHT' --filename capture.mkv
```

On macOS, list AVFoundation devices, then use the index for **Capture screen 0**
(1 on Proserpina during validation). This records a continuous display source;
crop to the app's physical pixel bounds during export.

```sh
ffmpeg -f avfoundation -list_devices true -i ''
ffmpeg -f avfoundation -framerate 30 -pixel_format nv12 -capture_cursor 1 \
  -i '1:none' -t 15 -r 30 -c:v h264_videotoolbox -b:v 30M capture.mkv
```

Device listing exits with an input error after printing the list. Grant the
recording process Screen Recording permission if macOS requests it. Both CLI
recorders require an unlocked graphical session. macOS also provides
`screencapture -v -V 15 -R X,Y,WIDTH,HEIGHT capture.mov`, with adaptive frame timing.

Export a continuous capture with aspect-preserving scaling and padding:

```sh
ffmpeg -i capture.mkv \
  -vf 'scale=1920:1080:force_original_aspect_ratio=decrease:force_divisible_by=2:flags=lanczos,pad=1920:1080:(ow-iw)/2:(oh-ih)/2,setsar=1' \
  -r 30 -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p \
  -c:a aac -b:a 192k -movflags +faststart demo.mp4
```

For a display capture, prepend `crop=W:H:X:Y,` to the export filter to isolate
the app. Never use screenshot loops as video input.
Show the starting state, deliberate interaction, and visible result with pauses
long enough to read. Play the actual exported MP4 before sharing; inspect text,
motion, framing, and audio. Check encoding with:

```sh
ffprobe -v error -count_frames -select_streams v:0 \
  -show_entries stream=codec_name,width,height,avg_frame_rate,nb_read_frames demo.mp4
ffmpeg -v error -i demo.mp4 -f null -
```
