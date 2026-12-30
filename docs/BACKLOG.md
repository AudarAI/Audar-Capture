# Contributor work queue

Start with a P0 row. Follow the existing issue where linked. For new work, search [open issues](https://github.com/AudarAI/Audar-Capture/issues) first, then use the delivery template with the row ID in the title. State your scope before starting. These IDs are planning references, not GitHub issue numbers.

## P0 · Verify existing reports on current main

| Owner area and issue | First action | Done when |
|---|---|---|
| Audio [#26](https://github.com/AudarAI/Audar-Capture/issues/26) | Retest after PRs #35 and #36 before changing capture | A1 passes and cold/warm timings attached |
| STT [#29](https://github.com/AudarAI/Audar-Capture/issues/29) | Trace finalisation and segment overlap separately | A2 passes with before/after timing and regression test |
| Meetings [#28](https://github.com/AudarAI/Audar-Capture/issues/28) | Trace API response through notes rendering | A3 distinguishes empty, failure and success |
| Meetings [#33](https://github.com/AudarAI/Audar-Capture/issues/33) | Separate session setup timing from Arabic segmentation | A4 evidence covers both timing and text |
| Translation [#30](https://github.com/AudarAI/Audar-Capture/issues/30) | Exercise silence, stop and immediate restart | A5 passes with deterministic session tests |
| Distribution [#32](https://github.com/AudarAI/Audar-Capture/issues/32) | Verify merged PRs #41 and #42. Use REL-03 for remaining packaging work | A6 passes. Track updater separately under REL-08 |

## New work · each row can become one issue

| ID / priority | Deliverable | Needs | Acceptance |
|---|---|---|---|
| REL-01 P0 | PR quality checks | None | Fork-safe analysis, formatting and test results, including demonstrated failure |
| REL-02 P0 | Three native build jobs | REL-01 | Each OS reports its own status and diagnostic artifact. No release secrets |
| REL-07 P0 | Platform audit | None | Fill [test matrix](ACCEPTANCE.md) with evidence and create gaps as separate issues |
| DATA-01 P0 | Validate processing disclosures | None | Trace [processing paths](../PRIVACY.md) with synthetic data and correct unsupported claims |
| REL-03 P0 | Signed Mac package under #32 | Mac build, signing access | A6 passes on a different Mac |
| REL-04 P0 | Draft GitHub release | REL-03 | Follow [release gates](RELEASE.md), test cancellation and verify checksums |
| UX-01 P0 | First-run microphone and shortcut practice | None | A7 passes for first run, denial and repeat visits |
| UX-02 P1 | Spoken language picker | Engine capability inventory | A8 passes, unsupported combinations explained |
| UX-03 P1 | Home shortcuts and history | None | [Home layout](design/README.md) works with zero and 50 dictations, custom shortcut and failed capture |
| UX-04 P1 | Meeting review and recovery | #28 findings | A3 passes in wide and narrow windows, transcript stays exportable |
| REL-05 P1 | Windows installer | REL-02, REL-07 | A9 passes on a clean Windows host |
| REL-06 P1 | Linux AppImage and DEB | REL-02, REL-07 | A9 passes per format, session type documented |
| REL-08 P1 | Reviewed app update flow | REL-04 | A10 passes including rejected tampered package |
| REL-09 P1 | What's New | REL-04 | Show once per installed version, dismiss and reopen from Help |
| REL-10 P1 | Website download handoff | Published release | Check links and labels per supported architecture, provide manual selection |
| LIB-01 P2 | Read-only unified history | DATA-01, UX-03 | A11 passes without duplicating authoritative records |
| REL-11 P2 | Opt-in beta builds | REL-08 | Stable clients never receive prereleases by default |
| REL-12 P2 | Package manager feasibility | Stable artifacts | Document ownership, signing, upgrade and rollback for one proposed channel |

For UI changes use the [design review checklist](design/README.md). For implementation boundaries see [architecture](ARCHITECTURE.md). Keep feature expansion out of regression fixes.
