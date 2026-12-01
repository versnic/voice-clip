# Voice Clip: record a voice note, play it back, copy it to the clipboard as a file, delete it.
# Paste it anywhere with Ctrl+V (it lands on the clipboard like a file copied in Explorer).

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, PresentationCore
Add-Type -Namespace Win32 -Name Mci -MemberDefinition @'
[DllImport("winmm.dll", CharSet = CharSet.Unicode)]
public static extern int mciSendString(string command, System.Text.StringBuilder returnValue, int returnLength, IntPtr hwndCallback);
[DllImport("winmm.dll", CharSet = CharSet.Unicode)]
public static extern bool mciGetErrorString(int error, System.Text.StringBuilder text, int length);
'@

function Invoke-Mci([string]$Command) {
    $code = [Win32.Mci]::mciSendString($Command, $null, 0, [IntPtr]::Zero)
    if ($code -ne 0) {
        $text = New-Object System.Text.StringBuilder 256
        [void][Win32.Mci]::mciGetErrorString($code, $text, 256)
        throw "Audio error: $text"
    }
}

Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
[void][Windows.Media.Transcoding.TranscodeFailureReason, Windows.Media.Transcoding, ContentType = WindowsRuntime]
[void][Windows.Media.Transcoding.MediaTranscoder, Windows.Media.Transcoding, ContentType = WindowsRuntime]
[void][Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media.MediaProperties, ContentType = WindowsRuntime]

function Wait-WinRt($Operation, [Type]$ResultType, [string]$InterfaceName) {
    $method = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq $InterfaceName
    } | Select-Object -First 1
    $task = $method.MakeGenericMethod($ResultType).Invoke($null, @($Operation))
    $task.Wait(-1) | Out-Null
    if ($task.Exception) { throw $task.Exception.GetBaseException() }
    $task
}

# wav is the recording itself; m4a, mp3, flac and wma use Windows' built-in encoder; the rest need ffmpeg.
$ffmpegArgs = @{
    'ogg'  = '-c:a', 'libopus', '-b:a', '48k'
    'opus' = '-c:a', 'libopus', '-b:a', '48k'
    'webm' = '-c:a', 'libopus', '-b:a', '48k'
    'aac'  = '-c:a', 'aac', '-b:a', '128k'
    # A real video: black vertical picture with the recording as sound.
    'mp4'  = '-f', 'lavfi', '-i', 'color=c=black:s=720x1280:r=30', '-shortest', '-c:v', 'libx264', '-tune', 'stillimage',
             '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart'
}
$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source
if (-not $ffmpeg) {
    # A shell opened before the install has the old PATH: look where winget puts ffmpeg.
    $ffmpeg = Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages') -Directory -Filter '*FFmpeg*' -ErrorAction SilentlyContinue |
        ForEach-Object { Get-ChildItem $_.FullName -Recurse -Filter ffmpeg.exe } | Select-Object -First 1 -ExpandProperty FullName
}
$formats = @('m4a', 'mp3', 'wav', 'flac', 'wma')
if ($ffmpeg) { $formats += 'ogg', 'opus', 'webm', 'aac', 'mp4' }

# Converts the wav recording to another format; the wav is kept.
function ConvertTo-Audio([string]$WavPath, [string]$OutPath, [string]$Format) {
    if ($ffmpegArgs.ContainsKey($Format)) {
        $output = & $ffmpeg -y -hide_banner -loglevel error -i $WavPath $ffmpegArgs[$Format] $OutPath 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Cannot convert to ${Format}: $output" }
        return
    }
    $quality = [Windows.Media.MediaProperties.AudioEncodingQuality]::High
    $profile = switch ($Format) {
        'm4a' { [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateM4a($quality) }
        'mp3' { [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateMp3($quality) }
        'flac' { [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateFlac($quality) }
        'wma' { [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateWma($quality) }
    }
    $source = (Wait-WinRt ([Windows.Storage.StorageFile]::GetFileFromPathAsync($WavPath)) ([Windows.Storage.StorageFile]) 'IAsyncOperation`1').Result
    $target = (Wait-WinRt ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync((Split-Path $OutPath))) ([Windows.Storage.StorageFolder]) 'IAsyncOperation`1').Result
    $out = (Wait-WinRt ($target.CreateFileAsync((Split-Path $OutPath -Leaf), [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile]) 'IAsyncOperation`1').Result
    $transcoder = New-Object Windows.Media.Transcoding.MediaTranscoder
    $prepared = (Wait-WinRt ($transcoder.PrepareFileTranscodeAsync($source, $out, $profile)) ([Windows.Media.Transcoding.PrepareTranscodeResult]) 'IAsyncOperation`1').Result
    if (-not $prepared.CanTranscode) { throw "Cannot convert to ${Format}: $($prepared.FailureReason)" }
    Wait-WinRt ($prepared.TranscodeAsync()) ([double]) 'IAsyncActionWithProgress`1' | Out-Null
}

# Recordings live in %TEMP%\voice-clip; leftovers from earlier runs are cleared at start.
$folder = Join-Path $env:TEMP 'voice-clip'
New-Item -ItemType Directory -Force $folder | Out-Null
Get-ChildItem $folder -File | Remove-Item -Force -ErrorAction SilentlyContinue

$script:file = $null
$script:recording = $false
$script:player = $null
$clock = New-Object System.Diagnostics.Stopwatch

[System.Windows.Forms.Application]::EnableVisualStyles()
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Voice Clip'
$form.FormBorderStyle = 'FixedToolWindow'
$form.StartPosition = 'CenterScreen'
$form.TopMost = $true
$form.AutoSize = $true
$form.AutoSizeMode = 'GrowAndShrink'
$form.AutoScaleMode = 'Dpi'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$layout = New-Object System.Windows.Forms.FlowLayoutPanel
$layout.FlowDirection = 'TopDown'
$layout.AutoSize = $true
$layout.Padding = New-Object System.Windows.Forms.Padding(8)
$form.Controls.Add($layout)

$status = New-Object System.Windows.Forms.Label
$status.AutoSize = $true
$status.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 8)
$status.Text = 'Ready'
$layout.Controls.Add($status)

$buttons = New-Object System.Windows.Forms.FlowLayoutPanel
$buttons.AutoSize = $true
$layout.Controls.Add($buttons)

function New-Button([string]$Text) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.AutoSize = $true
    $b.MinimumSize = New-Object System.Drawing.Size(80, 32)
    $buttons.Controls.Add($b)
    $b
}
$recordButton = New-Button 'Record'
$playButton = New-Button 'Play'
$copyButton = New-Button 'Copy'
$deleteButton = New-Button 'Delete'

$formatRow = New-Object System.Windows.Forms.FlowLayoutPanel
$formatRow.AutoSize = $true
$layout.Controls.Add($formatRow)
$formatLabel = New-Object System.Windows.Forms.Label
$formatLabel.Text = 'Copy as'
$formatLabel.AutoSize = $true
$formatLabel.Margin = New-Object System.Windows.Forms.Padding(3, 7, 3, 3)
$formatRow.Controls.Add($formatLabel)
$formatBox = New-Object System.Windows.Forms.ComboBox
$formatBox.DropDownStyle = 'DropDownList'
$formatBox.Width = 80
$formats | ForEach-Object { [void]$formatBox.Items.Add($_) }
$formatBox.SelectedIndex = 0
$formatRow.Controls.Add($formatBox)

function Format-Duration([TimeSpan]$Span) { '{0}:{1:00}' -f [int][math]::Floor($Span.TotalMinutes), $Span.Seconds }

function Update-Buttons {
    $has = [bool]$script:file -and -not $script:recording
    $recordButton.Text = if ($script:recording) { 'Stop' } else { 'Record' }
    $playButton.Enabled = $has
    $copyButton.Enabled = $has
    $deleteButton.Enabled = $has
}

function Stop-Playback {
    if ($script:player) { $script:player.Stop(); $script:player.Close(); $script:player = $null }
}

function Remove-Recording {
    Stop-Playback
    if ($script:file) {
        # The wav and every format copied from it share the same name.
        $mine = $formats | ForEach-Object { [System.IO.Path]::ChangeExtension($script:file, $_) }
        $clip = [System.Windows.Forms.Clipboard]::GetFileDropList()
        if ($mine | Where-Object { $clip.Contains($_) }) { [System.Windows.Forms.Clipboard]::Clear() }
        $mine | ForEach-Object { Remove-Item $_ -Force -ErrorAction SilentlyContinue }
        $script:file = $null
    }
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 200
$timer.Add_Tick({ $status.Text = "Recording  $(Format-Duration $clock.Elapsed)" })

function Invoke-Safely([scriptblock]$Action) {
    try { & $Action } catch {
        [void][System.Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Voice Clip', 'OK', 'Error')
    }
    Update-Buttons
}

$recordButton.Add_Click({ Invoke-Safely {
    if (-not $script:recording) {
        Remove-Recording
        Invoke-Mci 'open new type waveaudio alias voiceclip'
        Invoke-Mci 'set voiceclip alignment 2 bitspersample 16 samplespersec 44100 channels 1 bytespersec 88200'
        Invoke-Mci 'record voiceclip'
        $script:recording = $true
        $clock.Restart()
        $timer.Start()
        $status.Text = 'Recording  0:00'
    } else {
        $timer.Stop()
        $clock.Stop()
        $script:recording = $false
        $stamp = '{0:yyyyMMdd-HHmmss}' -f (Get-Date)
        $wav = Join-Path $folder "voice-$stamp.wav"
        try {
            Invoke-Mci 'stop voiceclip'
            Invoke-Mci "save voiceclip `"$wav`""
        } finally {
            [void][Win32.Mci]::mciSendString('close voiceclip', $null, 0, [IntPtr]::Zero)
        }
        $script:file = $wav
        $status.Text = "Recorded  $(Format-Duration $clock.Elapsed)"
    }
} })

$playButton.Add_Click({ Invoke-Safely {
    Stop-Playback
    $script:player = New-Object System.Windows.Media.MediaPlayer
    $script:player.Open([Uri]$script:file)
    $script:player.Play()
} })

$copyButton.Add_Click({ Invoke-Safely {
    $format = [string]$formatBox.SelectedItem
    $path = [System.IO.Path]::ChangeExtension($script:file, $format)
    if (-not (Test-Path $path)) {
        $status.Text = "Converting to $format..."
        $form.Refresh()
        ConvertTo-Audio $script:file $path $format
    }
    $list = New-Object System.Collections.Specialized.StringCollection
    [void]$list.Add($path)
    [System.Windows.Forms.Clipboard]::SetFileDropList($list)
    $status.Text = "Copied $format  $(Format-Duration $clock.Elapsed)  (Ctrl+V to paste)"
} })

$deleteButton.Add_Click({ Invoke-Safely {
    Remove-Recording
    $status.Text = 'Deleted'
} })

$form.Add_FormClosing({
    $timer.Stop()
    if ($script:recording) { [void][Win32.Mci]::mciSendString('close voiceclip', $null, 0, [IntPtr]::Zero) }
    Stop-Playback
})

Update-Buttons
[void]$form.ShowDialog()
