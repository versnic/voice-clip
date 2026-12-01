# voice-clip

A tiny voice recorder for Windows: record a voice message, listen to it, and copy it to the clipboard as an audio file. Paste it with `Ctrl+V` into any chat, email, document or folder, as if you had copied the file in Explorer. No install, no account, nothing leaves your PC.

Handy for sending voice notes from a desktop app or web chat that has no record button, or for quick audio memos.

## Download

1. Download `voice-clip.zip` from the [latest release](https://github.com/versnic/voice-clip/releases/latest).
2. Unzip it anywhere, for example in your Documents.
3. Double-click `Voice Clip.cmd`. For a desktop shortcut, right-click it and choose **Show more options** > **Send to** > **Desktop (create shortcut)**.

If Windows shows a security warning because the file came from the internet, click **Run** (or **More info** > **Run anyway**). To avoid the warning, right-click the zip before unzipping it, choose **Properties**, tick **Unblock** and click **OK**.

## Use

Double-click `Voice Clip.cmd`. A small window opens with four buttons:

- **Record** / **Stop**: record from the default microphone.
- **Play**: listen to the recording.
- **Copy**: put the recording on the clipboard in the format picked under **Copy as**.
- **Delete**: remove the recording and clear the clipboard if it holds it.

Recordings live in `%TEMP%\voice-clip` and are cleared the next time the app starts.

## Formats

`m4a`, `mp3`, `wav`, `flac` and `wma` work out of the box, using the encoder built into Windows. If [ffmpeg](https://ffmpeg.org) is installed (for example `winget install Gyan.FFmpeg`), `ogg`, `opus`, `webm`, `aac` and `mp4` appear too. Every format is sound only, `mp4` included.

## Requirements

Windows 10 or 11 with Windows PowerShell 5.1, which ships with Windows.

## License

[MIT](LICENSE)
