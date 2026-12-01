# voice-clip

Record a voice note, play it back, and copy it to the clipboard as a file. Paste it anywhere with `Ctrl+V`, as if you had copied it in Explorer. Windows only, no install.

## Use

Double-click `Voice Clip.cmd`. A small window opens with four buttons:

- **Record** / **Stop**: record from the default microphone.
- **Play**: listen to the recording.
- **Copy**: put the recording on the clipboard in the format picked under **Copy as**.
- **Delete**: remove the recording and clear the clipboard if it holds it.

Recordings live in `%TEMP%\voice-clip` and are cleared the next time the app starts.

## Formats

`m4a`, `mp3`, `wav`, `flac` and `wma` work out of the box, using the encoder built into Windows. If [ffmpeg](https://ffmpeg.org) is installed (for example `winget install Gyan.FFmpeg`), `ogg`, `opus`, `webm`, `aac` and `mp4` appear too. `mp4` is a black vertical video with the recording as its sound, which is handy for apps that only accept video.

## Requirements

Windows 10 or 11 with Windows PowerShell 5.1, which ships with Windows.

## License

[MIT](LICENSE)
