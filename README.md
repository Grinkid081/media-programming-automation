# Media Programming & Automation Portfolio

A small, evidence-led portfolio of media automation and production engineering work.

**Focus:** FFmpeg video processing, audio/video assembly, media workflow design, production validation, and Python-based automation architecture.

## Projects

### 1. Stories Before Us — FFmpeg documentary renderer
A PowerShell automation script built around FFmpeg and FFprobe to assemble a documentary master from a numbered clip sequence and a narration track.

The original production script:
- checks that FFmpeg and FFprobe are installed;
- verifies the narration file and all source clips before rendering;
- reads the narration duration with FFprobe;
- calculates a target duration for each clip;
- normalizes clips to 1920×1080, 30 FPS, H.264 and yuv420p;
- concatenates the normalized segments;
- muxes the narration into the final MP4.

See [`scripts/render_documentary.ps1`](scripts/render_documentary.ps1) and [`case-studies/stories-before-us.md`](case-studies/stories-before-us.md).

### 2. Northwider — newsroom media pipeline
A newsroom automation project with a documented pipeline for source intake, story processing, production, media packaging, and editorial review.

The project documentation describes:
- text-to-speech and graphics production;
- FFmpeg-based video production;
- production manifest validation;
- generated video, captions, article and social-copy assets;
- WordPress draft preparation;
- retries, locks, and a human approval gate for consequential stories.

See [`case-studies/northwider.md`](case-studies/northwider.md).

### 3. Super Machine 9.0 — AI execution reliability tests
The available test material includes tests for budget enforcement, provider fallback, retry accounting, and execution reliability. The portfolio describes the test intent without claiming a fresh test run from this packaged copy.

See [`evidence/ai-reliability-test-notes.md`](evidence/ai-reliability-test-notes.md).

## Repository contents

```text
.
├── README.md
├── scripts/
│   └── render_documentary.ps1
├── case-studies/
│   ├── stories-before-us.md
│   └── northwider.md
└── evidence/
    └── ai-reliability-test-notes.md
```

## Run the documentary renderer

Requirements:
- Windows PowerShell 5.1 or PowerShell 7+
- FFmpeg and FFprobe available on `PATH`
- a narration audio file
- a UTF-8 text manifest containing one source video path per line

Example:

```powershell
.\scripts
ender_documentary.ps1 `
  -ClipManifest .\clips.txt `
  -AudioPath .
arration.m4a `
  -OutputPath .\documentary-master.mp4
```

The renderer uses the narration duration to allocate a uniform target duration to each clip. This is a simple assembly strategy; a production edit may require per-shot timing, transitions, subtitles, music mixing, and editorial review.

## Evidence and scope

This repository is a public-facing portfolio sample based on prior project materials. It contains a reusable renderer and written technical case studies. It does **not** include the full Northwider application source, private API credentials, customer data, generated media assets, or private production files.

Before describing any project as deployed, publicly available, or independently tested, attach the corresponding live repository, demo, deployment record, or test output.
## Windows render test

The renderer was executed successfully on Windows using FFmpeg 9.1 and FFprobe.

**Test setup:**
- Two synthetic 1280×720 source clips.
- One 10-second AAC narration file.
- One 2-second source clip and one 8-second source clip.
- A target allocation of 5 seconds per clip.

**Results:**
- Short-clip extension and long-clip trimming completed.
- Final video rendered at 1920×1080.
- One video stream and one audio stream detected.
- Narration duration: 10 seconds.
- Output duration: 10 seconds.
- Automated render validation passed.
- Full-file FFmpeg decode check completed without reported errors.

**Output:** `test-render.mp4`

This was a successful synthetic-media integration test. It does not represent a full documentary production test.
## Automated smoke test

The repository's PowerShell smoke-test script was downloaded and executed successfully on Windows.

**Test script:** `tests/run-renderer-smoke-test.ps1`

**Test procedure:**
- Generated two synthetic video clips automatically.
- Generated a 10-second AAC narration track.
- Executed `scripts/render_documentary.ps1`.
- Checked the output duration, video resolution and audio stream.
- Removed temporary test files after execution.

**Verified results:**
- Renderer validation: passed.
- Output duration: 10 seconds.
- Video resolution: 1920×1080.
- Audio stream: detected.
- Final status: `SMOKE TEST PASSED`.
- - Full-file video and audio decode check: passed without reported errors.

The automated smoke test completed successfully using FFmpeg 9.1 on Windows.
