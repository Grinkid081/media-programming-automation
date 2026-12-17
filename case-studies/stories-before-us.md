# Case study: Stories Before Us documentary renderer

## Problem

A documentary episode was assembled from a large set of individually generated video clips and a separately produced narration track. Repeating the same manual normalization and assembly steps for every episode would be slow and error-prone.

## Implementation

A PowerShell orchestration script uses FFmpeg and FFprobe to automate the master render:

1. Checks that the required media tools and input files exist.
2. Reads the narration duration with FFprobe.
3. Divides the narration duration across the supplied clip sequence.
4. Normalizes each clip to a consistent 1920×1080 frame, frame rate, H.264 encoding, and pixel format.
5. Writes a concat-demuxer manifest and joins the normalized segments.
6. Adds the narration as an AAC audio stream and exports an MP4.

The original production version was configured for a 65-clip episode. The portfolio version generalizes the clip list into a text manifest so the same workflow can be reused with other projects.

## Engineering considerations

- Input validation happens before the render begins.
- FFmpeg exit codes are checked after each processing stage.
- Temporary render files are isolated in a working directory and removed at the end.
- The script exposes frame rate and CRF as parameters rather than hard-coding every output choice.
- The uniform clip-duration method is intentionally simple. For a final editorial cut, shot durations should be set individually to match narration, pacing, and scene changes.

## How to reproduce

Create a UTF-8 `clips.txt` file with one video path per line. Relative paths are resolved from the manifest's directory.

```text
scene-001.mp4
scene-002.mp4
scene-003.mp4
```

Run:

```powershell
.\scripts
ender_documentary.ps1 `
  -ClipManifest .\clips.txt `
  -AudioPath .
arration.m4a `
  -OutputPath .\documentary-master.mp4
```

## Evidence boundary
The portfolio script is a generalized, cleaned-up version of a prior production renderer. The source project record documents a 65-clip render, FFprobe duration calculation, 1080p/30 FPS normalization, concatenation, and narration muxing.

The packaged renderer has since passed an automated Windows smoke test using FFmpeg 9.1. The test generated two synthetic clips of different durations, assembled them with a 10-second narration track, and verified the 1920×1080 output, audio stream, 10-second duration, and full-file decode. This test validates the synthetic-media workflow but does not constitute a full 65-clip documentary production test.

The portfolio script is a generalized, cleaned-up version of a prior production renderer. The source project record documents a 65-clip render, FFprobe duration calculation, 1080p/30 FPS normalization, concatenation, and narration muxing. This packaged copy has not been independently executed in the portfolio environment.
