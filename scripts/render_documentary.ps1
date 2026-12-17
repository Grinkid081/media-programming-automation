[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ClipManifest,

    [Parameter(Mandatory = $true)]
    [string]$AudioPath,

    [Parameter(Mandatory = $true)]
    [string]$OutputPath,

    [ValidateRange(1, 120)]
    [int]$FrameRate = 30,

    [ValidateRange(1, 100)]
    [int]$Crf = 20,

    [string]$WorkDirectory = ""
)

$ErrorActionPreference = "Stop"

function Assert-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "$Name was not found on PATH. Install FFmpeg and ensure ffmpeg/ffprobe are available."
    }
}

Assert-Command "ffmpeg"
Assert-Command "ffprobe"

foreach ($Path in @($ClipManifest, $AudioPath)) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Required input file not found: $Path"
    }
}

$Clips = Get-Content -LiteralPath $ClipManifest |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ -and -not $_.StartsWith("#") }

if ($Clips.Count -lt 1) {
    throw "The clip manifest contains no video paths."
}

$ManifestDirectory = Split-Path -Parent (Resolve-Path -LiteralPath $ClipManifest)
$ResolvedClips = @()

foreach ($Clip in $Clips) {
    $Candidate = if ([IO.Path]::IsPathRooted($Clip)) {
        $Clip
    } else {
        Join-Path $ManifestDirectory $Clip
    }

    if (-not (Test-Path -LiteralPath $Candidate -PathType Leaf)) {
        throw "Source clip not found: $Candidate"
    }

    $ResolvedClips += (Resolve-Path -LiteralPath $Candidate).Path
}

$AudioPath = (Resolve-Path -LiteralPath $AudioPath).Path
$OutputFullPath = [IO.Path]::GetFullPath($OutputPath)
$OutputDirectory = Split-Path -Parent $OutputFullPath
if ($OutputDirectory -and -not (Test-Path $OutputDirectory)) {
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
}

$CreatedWorkDirectory = [string]::IsNullOrWhiteSpace($WorkDirectory)
if ($CreatedWorkDirectory) {
    $WorkDirectory = Join-Path ([IO.Path]::GetTempPath()) ("media-render-" + [guid]::NewGuid().ToString("N"))
}
$WorkDirectory = [IO.Path]::GetFullPath($WorkDirectory)
New-Item -ItemType Directory -Path $WorkDirectory -Force | Out-Null

try {
    $DurationText = (& ffprobe -v error -show_entries format=duration -of default=nk=1:nw=1 "$AudioPath").Trim()
    if ($LASTEXITCODE -ne 0) { throw "FFprobe could not read the narration duration." }

    $AudioDuration = [double]::Parse($DurationText, [Globalization.CultureInfo]::InvariantCulture)
    if ($AudioDuration -le 0) { throw "Narration duration must be greater than zero." }

    $SegmentDuration = $AudioDuration / $ResolvedClips.Count
    $ConcatList = Join-Path $WorkDirectory "concat.txt"
    if (Test-Path $ConcatList) { Remove-Item -LiteralPath $ConcatList -Force }

    Write-Host ("Narration: {0:N2}s | Clips: {1} | Target per clip: {2:N2}s" -f `
        $AudioDuration, $ResolvedClips.Count, $SegmentDuration)

    for ($Index = 0; $Index -lt $ResolvedClips.Count; $Index++) {
        $Number = $Index + 1
        $Source = $ResolvedClips[$Index]
        $Segment = Join-Path $WorkDirectory ("segment_{0:D4}.mp4" -f $Number)

        Write-Progress -Activity "Normalizing video clips" `
            -Status ("Clip {0} of {1}" -f $Number, $ResolvedClips.Count) `
            -PercentComplete (($Number / $ResolvedClips.Count) * 100)

        & ffmpeg -y -hide_banner -loglevel error -i "$Source" `
            -t $SegmentDuration -an `
            -vf "scale=1920:1080:force_original_aspect_ratio=decrease,pad=1920:1080:(ow-iw)/2:(oh-ih)/2,fps=$FrameRate,format=yuv420p" `
            -c:v libx264 -preset veryfast -crf $Crf -g ($FrameRate * 2) `
            -movflags +faststart "$Segment"

        if ($LASTEXITCODE -ne 0) {
            throw "FFmpeg failed while processing clip $Number."
        }

        # Escape apostrophes for FFmpeg's concat-demuxer file syntax.
        $Escaped = $Segment.Replace("\", "/").Replace("'", "'\''")
        $Line = "file '$Escaped'"
        if ($Index -eq 0) {
            [IO.File]::WriteAllText($ConcatList, $Line + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
        } else {
            [IO.File]::AppendAllText($ConcatList, $Line + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
        }
    }

    Write-Progress -Activity "Normalizing video clips" -Completed

    $SilentVideo = Join-Path $WorkDirectory "video_only.mp4"
    & ffmpeg -y -hide_banner -loglevel error -f concat -safe 0 `
        -i "$ConcatList" -c copy "$SilentVideo"
    if ($LASTEXITCODE -ne 0) { throw "FFmpeg failed while concatenating the normalized clips." }

    & ffmpeg -y -hide_banner -loglevel error -i "$SilentVideo" -i "$AudioPath" `
        -map 0:v:0 -map 1:a:0 -c:v copy -c:a aac -b:a 192k `
        -shortest -movflags +faststart "$OutputFullPath"
    if ($LASTEXITCODE -ne 0) { throw "FFmpeg failed while muxing the narration." }

    Write-Host "Render completed: $OutputFullPath" -ForegroundColor Green
}
finally {
    if ($CreatedWorkDirectory -and (Test-Path -LiteralPath $WorkDirectory)) {
        Remove-Item -LiteralPath $WorkDirectory -Recurse -Force
    }
}
