# Desktop design brief · proposed

Design for two moments. A new user needs proof that their voice reaches the right place. A returning user wants to start quickly or recover something they said. Keep Express, Remember, Act and Protect as planning vocabulary. Label controls with the task.

## First run

    Audar Capture                         2 of 3 · Check your microphone

    Say something at your normal volume.
    [ MacBook Microphone            ▾ ]     ▁ ▂ ▅ ▇ ▄ ▂    Sound detected
    Processing on this Mac                  [ Try another input ]

    Back                                               [ Test shortcut → ]

1. Choose dictation, meetings or translation. Offer searchable spoken languages with native names, regional variants and optional secondary languages. Separate interface language from speech settings. Show only options supported by the selected engine.
2. Explain processing location. Ask for the microphone at first use, Accessibility for insertion and optional system audio for meetings. Show a level meter, device switcher and a path back from denied permissions. Skip irrelevant steps.
3. Try the chosen task. For dictation, show the actual bound key lighting up and a private editable sample field. Keep the result inside the playground. Offer retry and discard. For meetings, record and play back a short sample. For translation, identify the cloud path before sending.

Make tutorials replayable from Help. Let people skip practice. Never ask them to complete a tutorial for another feature.

## Home

    Audar Capture       │ Home                               Search captures
    Home                │
    Meeting notes       │ [Hold Fn to dictate] [New meeting] [Import file]
    Live translation    │ Microphone ready · Dictation on this Mac
    Library             │
                        │ Recent                              View all
    Clipboard           │ Team planning     Meeting    Processing…     10:30
    Shortcuts           │ رسالة للفريق       Dictation  Saved            09:20
    Settings            │ Client call       Import     Retry            08:10

Today Home contains dictation history. Until the library exists, label this list “Recent dictations”. Show the configured shortcut. With no history offer a sample. On failure keep the last recoverable result and one next action. Put logs under diagnostics. Hide device navigation until pairing exists.

## During capture and review

    [● Recording  02:14]   Mic + System   [Pause] [Stop]
    ------------------------------------------------------
    Transcript                      │ Notes
    02:02  Maya   الموعد Thursday   │ Generate notes · Cloud
    02:10  Sam    At 3 PM.          │ [Review what will be sent]
    [Play from timestamp]           │ [Export transcript]

Use a compact non-activating dictation bar showing listening, processing and retry states. Never steal focus from the insertion target. For meetings keep recording status visible while notes load. A notes failure must leave the transcript usable. In narrow windows switch to Transcript and Notes tabs. For translation offer a source/target selector, floating subtitles and a visible stop control.

## Visual and interaction rules

Use [existing theme tokens](../../lib/ui/theme/tokens.dart) and shared components. Prefer a quiet background, one accent and a clear primary control. Collapse the rail before clipping content. Keep keyboard focus visible, provide text equivalents for sound levels and announce state changes without reading every meter tick. Respect reduced motion. Mirror navigation in RTL layouts while preserving timestamps and shortcut labels. Test mixed Arabic and English at enlarged text sizes.

For review submit light and dark screenshots, a narrow layout, RTL, empty and failure states. Use invented sample content. Do not ship third-party screenshots or logos.
