# Case study: Northwider newsroom media pipeline

## Project goal

Northwider was developed as an automated newsroom workflow that moves candidate stories through research, editorial review, media production, and publication preparation.

## Documented workflow

The project README describes this lifecycle:

```text
RADAR
  → FETCH SOURCE BODY
  → CLUSTER
  → EDITORIAL
  → DEVELOPING WATCH
  → HUMAN GATE WHEN REQUIRED
  → PRODUCTION
  → READY PACKAGE
  → WORDPRESS DRAFT
  → MANUAL SOCIAL DISTRIBUTION
```

## Media-programming components

The available project documentation and source excerpts identify:

- text-to-speech production;
- graphics and visual asset generation;
- FFmpeg-based video production;
- production manifest validation;
- generated video, captions, articles, and social copy in a ready package;
- WordPress draft preparation;
- worker locks and retry handling;
- a human approval gate for consequential stories.

The source records also identify media modules for verification, voice generation, visual runtime, render manifests, and media planning.

## Engineering approach

The workflow separates story discovery and editorial decisions from asset production. A ready package gives the editor access to generated media and copy, while consequential material remains subject to human review before publication.

## What this portfolio can prove today

The available README and source excerpts support the architecture and feature descriptions above. They do not constitute a complete public source release of the Northwider application. A public code repository or live demo should be linked only after the actual source has been reviewed, secrets removed, and the deployment checked.

## Suggested public evidence to add

- a redacted architecture diagram;
- a short screen recording of the dashboard using synthetic data;
- selected source modules after a security review;
- test output from a clean environment;
- a demo ready-package export with sample media.
