
$ErrorActionPreference = "Stop"

Write-Host "Starting renderer smoke test..."

$RepoRoot = Split-Path -Parent $PSScriptRoot
$RendererPath = Join-Path $RepoRoot "scripts\render_documentary.ps1"

if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
    throw "FFmpeg is not available in PATH."
}

if (-not (Get-Command ffprobe -ErrorAction SilentlyContinue)) {
    throw "FFprobe is not available in PATH."
}

if (-not (Test-Path $RendererPath)) {
    throw "Renderer script not found: $RendererPath"
}

$TestRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("renderer-smoke-" + [guid]::NewGuid().ToString("N"))
$ClipsDir = Join-Path $TestRoot "clips"
$OutputDir = Join-Path $TestRoot "output"

New-Item -ItemType Directory -Force -Path $ClipsDir, $OutputDir | Out-Null

try {
    $ShortClip = Join-Path $ClipsDir "short.mp4"
    $LongClip = Join-Path $ClipsDir "long.mp4"
    $AudioPath = Join-Path $TestRoot "narration.m4a"
    $ManifestPath = Join-Path $TestRoot "clips.txt"
    $OutputPath = Join-Path $OutputDir "test-render.mp4"

    Write-Host "Generating short synthetic clip..."
    & ffmpeg -y -v error -f lavfi -i "color=c=blue:s=1280x720:r=30:d=2" -an -c:v libx264 -pix_fmt yuv420p $ShortClip
    if ($LASTEXITCODE -ne 0) { throw "Short clip generation failed." }

    Write-Host "Generating long synthetic clip..."
    & ffmpeg -y -v error -f lavfi -i "color=c=red:s=1280x720:r=30:d=8" -an -c:v libx264 -pix_fmt yuv420p $LongClip
    if ($LASTEXITCODE -ne 0) { throw "Long clip generation failed." }

    Write-Host "Generating 10-second narration..."
    & ffmpeg -y -v error -f lavfi -i "sine=frequency=440:duration=10" -c:a aac -b:a 192k $AudioPath
    if ($LASTEXITCODE -ne 0) { throw "Narration generation failed." }

    Set-Content -Path $ManifestPath -Value @("clips/short.mp4", "clips/long.mp4") -Encoding UTF8

    Write-Host "Running documentary renderer..."
    & $RendererPath -ClipManifest $ManifestPath -AudioPath $AudioPath -OutputPath $OutputPath

    if ($LASTEXITCODE -ne 0) {
        throw "Renderer process returned a non-zero exit code."
    }

    if (-not (Test-Path $OutputPath)) {
        throw "Expected output file was not created."
    }

    Write-Host "Checking output duration..."
    $DurationText = & ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 $OutputPath
    if ($LASTEXITCODE -ne 0) { throw "Could not read output duration." }

    $Duration = [double]::Parse($DurationText, [Globalization.CultureInfo]::InvariantCulture)
    if ([math]::Abs($Duration - 10) -gt 0.5) {
        throw "Unexpected output duration: $Duration seconds."
    }

    Write-Host "Checking video dimensions..."
    $Dimensions = & ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 $OutputPath
    if ($LASTEXITCODE -ne 0 -or $Dimensions.Trim() -ne "1920x1080") {
        throw "Unexpected video dimensions: $Dimensions"
    }

    Write-Host "Checking audio stream..."
    & ffprobe -v error -select_streams a:0 -show_entries stream=codec_type -of csv=p=0 $OutputPath | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Audio stream check failed." }
    Write-Host "Checking full-file video and audio decode..."
& ffmpeg -v error -i $OutputPath -f null -
if ($LASTEXITCODE -ne 0) {
    throw "Full-file FFmpeg decode check failed."
}

    Write-Host ""
    Write-Host "SMOKE TEST PASSED"
    Write-Host "Output duration: $Duration seconds"
    Write-Host "Video dimensions: $Dimensions"
}
finally {
    if (Test-Path $TestRoot) {
        Remove-Item -Path $TestRoot -Recurse -Force
    }
}
