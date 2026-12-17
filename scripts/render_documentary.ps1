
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

function Get-ProbeDuration([string]$Path) {
    $Result = & ffprobe -v error `
        -show_entries format=duration `
        -of default=noprint_wrappers=1:nokey=1 `
        "$Path"

    if ($LASTEXITCODE -ne 0) {
        throw "FFprobe could not read duration: $Path"
    }

    $Value = ($Result -join "").Trim()
    $Duration = [double]::Parse(
        $Value,
        [Globalization.CultureInfo]::InvariantCulture
    )

    if ([double]::IsNaN($Duration) -or
        [double]::IsInfinity($Duration) -or
        $Duration -le 0) {
        throw "Invalid media duration: $Path"
    }

    return $Duration
}

Assert-Command "ffmpeg"
Assert-Command "ffprobe"

foreach ($Path in @($ClipManifest, $AudioPath)) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Required input file not found: $Path"
    }
}

$Clips = @(
    Get-Content -LiteralPath $ClipManifest |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith("#") }
)

if ($Clips.Count -lt 1) {
    throw "The clip manifest contains no video paths."
}

$ManifestDirectory = Split-Path -Parent (
    Resolve-Path -LiteralPath $ClipManifest
)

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

    $ResolvedClips += (
        Resolve-Path -LiteralPath $Candidate
    ).Path
}

$AudioPath = (
    Resolve-Path -LiteralPath $AudioPath
).Path

# Confirm that the narration contains an audio stream.
$AudioStream = & ffprobe -v error `
    -select_streams a:0 `
    -show_entries stream=codec_type `
    -of default=noprint_wrappers=1:nokey=1 `
    "$AudioPath"

if ($LASTEXITCODE -ne 0) {
    throw "FFprobe could not inspect the narration file."
}

if (($AudioStream -join "").Trim() -ne "audio") {
    throw "The narration file does not contain an audio stream."
}

$AudioDuration = Get-ProbeDuration $AudioPath

$OutputFullPath = [IO.Path]::GetFullPath($OutputPath)
$OutputDirectory = Split-Path -Parent $OutputFullPath

if ($OutputDirectory -and
    -not (Test-Path -LiteralPath $OutputDirectory)) {
    New-Item -ItemType Directory `
        -Path $OutputDirectory `
        -Force | Out-Null
}

$CreatedWorkDirectory = [string]::IsNullOrWhiteSpace(
    $WorkDirectory
)

if ($CreatedWorkDirectory) {
    $WorkDirectory = Join-Path `
        ([IO.Path]::GetTempPath()) `
        ("media-render-" + [guid]::NewGuid().ToString("N"))
}

$WorkDirectory = [IO.Path]::GetFullPath($WorkDirectory)

New-Item -ItemType Directory `
    -Path $WorkDirectory `
    -Force | Out-Null

try {
    $SegmentDuration = $AudioDuration / $ResolvedClips.Count

    # Round up so the total video frame count cannot
    # fall short of the narration duration.
    $FramesPerSegment = [int][Math]::Ceiling(
        $SegmentDuration * $FrameRate
    )

    if ($FramesPerSegment -lt 1) {
        throw "Calculated segment frame count is invalid."
    }

    $ConcatList = Join-Path $WorkDirectory "concat.txt"

    if (Test-Path -LiteralPath $ConcatList) {
        Remove-Item -LiteralPath $ConcatList -Force
    }

    $Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    Write-Host (
        "Narration: {0:N2}s | Clips: {1} | Target: {2} frames per clip" -f `
        $AudioDuration,
        $ResolvedClips.Count,
        $FramesPerSegment
    )

    for ($Index = 0; $Index -lt $ResolvedClips.Count; $Index++) {
        $Number = $Index + 1
        $Source = $ResolvedClips[$Index]

        $Segment = Join-Path $WorkDirectory (
            "segment_{0:D4}.mp4" -f $Number
        )

        Write-Progress `
            -Activity "Normalizing video clips" `
            -Status ("Clip {0} of {1}" -f $Number, $ResolvedClips.Count) `
            -PercentComplete (
                ($Number / $ResolvedClips.Count) * 100
            )

        # tpad clones the final frame when a source clip
        # is shorter than its allocated duration.
        # -frames:v trims longer clips to the exact target.
        $VideoFilter = (
            "scale=1920:1080:force_original_aspect_ratio=decrease," +
            "pad=1920:1080:(ow-iw)/2:(oh-ih)/2," +
            "fps=$FrameRate," +
            "format=yuv420p," +
            "tpad=stop_mode=clone:stop_duration=$SegmentDuration"
        )

        & ffmpeg -y -hide_banner -loglevel error `
            -i "$Source" `
            -an `
            -vf $VideoFilter `
            -frames:v $FramesPerSegment `
            -c:v libx264 `
            -preset veryfast `
            -crf $Crf `
            -g ($FrameRate * 2) `
            -movflags +faststart `
            "$Segment"

        if ($LASTEXITCODE -ne 0) {
            throw "FFmpeg failed while processing clip $Number."
        }

        if (-not (Test-Path -LiteralPath $Segment -PathType Leaf)) {
            throw "Normalized segment was not created: $Segment"
        }

        if ((Get-Item -LiteralPath $Segment).Length -le 0) {
            throw "Normalized segment is empty: $Segment"
        }

        # Escape apostrophes for FFmpeg concat-demuxer syntax.
        $Escaped = $Segment.Replace("\", "/").Replace("'", "'\''")
        $Line = "file '$Escaped'"

        if ($Index -eq 0) {
            [IO.File]::WriteAllText(
                $ConcatList,
                $Line + [Environment]::NewLine,
                $Utf8NoBom
            )
        } else {
            [IO.File]::AppendAllText(
                $ConcatList,
                $Line + [Environment]::NewLine,
                $Utf8NoBom
            )
        }
    }

    Write-Progress `
        -Activity "Normalizing video clips" `
        -Completed

    $SilentVideo = Join-Path $WorkDirectory "video_only.mp4"

    & ffmpeg -y -hide_banner -loglevel error `
        -f concat -safe 0 `
        -i "$ConcatList" `
        -c copy `
        "$SilentVideo"

    if ($LASTEXITCODE -ne 0) {
        throw "FFmpeg failed while concatenating normalized clips."
    }

    if (-not (Test-Path -LiteralPath $SilentVideo -PathType Leaf)) {
        throw "Concatenated video was not created."
    }

    # The frame allocation ensures the video is not
    # intentionally shorter than the narration.
    # -shortest keeps the final output aligned to the audio.
    & ffmpeg -y -hide_banner -loglevel error `
        -i "$SilentVideo" `
        -i "$AudioPath" `
        -map 0:v:0 `
        -map 1:a:0 `
        -c:v copy `
        -c:a aac `
        -b:a 192k `
        -shortest `
        -movflags +faststart `
        "$OutputFullPath"

    if ($LASTEXITCODE -ne 0) {
        throw "FFmpeg failed while muxing the narration."
    }

    # --------------------------------------------------
    # FINAL OUTPUT VALIDATION
    # --------------------------------------------------

    if (-not (Test-Path -LiteralPath $OutputFullPath -PathType Leaf)) {
        throw "Final MP4 was not created."
    }

    $OutputFile = Get-Item -LiteralPath $OutputFullPath

    if ($OutputFile.Length -le 0) {
        throw "Final MP4 is empty."
    }

    # Inspect output streams and video dimensions.
    $ProbeLines = & ffprobe -v error `
        -show_entries stream=codec_type,width,height `
        -of json `
        "$OutputFullPath"

    if ($LASTEXITCODE -ne 0) {
        throw "FFprobe could not validate the final MP4."
    }

    $ProbeData = ($ProbeLines -join "`n") | ConvertFrom-Json

    $VideoStreams = @(
        $ProbeData.streams |
            Where-Object { $_.codec_type -eq "video" }
    )

    $AudioStreams = @(
        $ProbeData.streams |
            Where-Object { $_.codec_type -eq "audio" }
    )

    if ($VideoStreams.Count -lt 1) {
        throw "Final MP4 contains no video stream."
    }

    if ($AudioStreams.Count -lt 1) {
        throw "Final MP4 contains no audio stream."
    }

    if ($VideoStreams[0].width -ne 1920 -or
        $VideoStreams[0].height -ne 1080) {
        throw "Unexpected video dimensions. Expected 1920x1080."
    }

    $OutputDuration = Get-ProbeDuration $OutputFullPath

    # Allow a small tolerance for container and codec timing.
    $DurationTolerance = [Math]::Max(
        0.5,
        (2.0 / $FrameRate)
    )

    if ($OutputDuration -lt ($AudioDuration - $DurationTolerance)) {
        throw (
            "Output is shorter than expected. Narration: {0:N2}s; Output: {1:N2}s" -f `
            $AudioDuration,
            $OutputDuration
        )
    }

    Write-Host ""
    Write-Host "RENDER VALIDATION PASSED" -ForegroundColor Green
    Write-Host "Output: $OutputFullPath"
    Write-Host "File size: $([Math]::Round($OutputFile.Length / 1MB, 2)) MB"
    Write-Host "Video: 1920x1080"
    Write-Host "Video streams: $($VideoStreams.Count)"
    Write-Host "Audio streams: $($AudioStreams.Count)"
    Write-Host "Narration duration: $([Math]::Round($AudioDuration, 2))s"
    Write-Host "Output duration: $([Math]::Round($OutputDuration, 2))s"

}
finally {
    if ($CreatedWorkDirectory -and
        (Test-Path -LiteralPath $WorkDirectory)) {
        Remove-Item -LiteralPath $WorkDirectory `
            -Recurse -Force
    }
}
