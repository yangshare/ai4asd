# TTS placeholder synthesis. Reads voices.json (UTF-8), outputs tts_raw/*.wav
# 44.1kHz 16bit mono, slow rate. All-ASCII script body on purpose (PS5.1 encoding safety).
param()
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Speech

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$cfg = Get-Content -Raw -Encoding UTF8 (Join-Path $here "voices.json") | ConvertFrom-Json
$rawDir = Join-Path $here "tts_raw"
New-Item -ItemType Directory -Force -Path $rawDir | Out-Null

$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.SelectVoice($cfg.voice)
$s.Rate = [int]$cfg.rate
$fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(44100, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)

$i = 0
foreach ($it in $cfg.items) {
    $i++
    $out = Join-Path $rawDir $it.out
    $s.SetOutputToWaveFile($out, $fmt)
    $s.Speak($it.text)
    $s.SetOutputToNull()
    Write-Output ("{0}/{1} {2}" -f $i, $cfg.items.Count, $it.out)
}
$s.Dispose()
Write-Output "TTS DONE"
