# Local Conversation Workspace Plan

## Goal

Turn FluidVoice into a completely local alternative to the core single-user
experience of Otter.ai and Sonix.ai while preserving the existing menu-bar
dictation workflow.

The product should let a user record or import media, produce a
speaker-attributed and time-synchronized transcript, edit it while listening,
search their conversation library, generate useful notes locally, and export
the result in common formats. Audio, transcripts, speaker data, prompts,
embeddings, and generated notes must remain on the Mac.

## Product Position

Otter's center of gravity is live meetings and collaborative conversation
review. Sonix focuses more heavily on accurate post-production editing,
search, subtitles, translation, analysis, and export.

FluidVoice should initially target the strongest local overlap:

- Record microphone and system audio without a cloud meeting bot.
- Import common audio and video formats.
- Produce timed, speaker-attributed transcripts.
- Edit transcripts with synchronized audio playback.
- Search a local conversation library and jump to matching timestamps.
- Generate summaries, chapters, decisions, and action items locally.
- Export text, structured data, and subtitle formats.

Cloud meeting bots, shared links, real-time collaboration, team
administration, CRM sync, and mobile sync should not define the first release.

## Current Starting Point

FluidVoice already has several useful foundations:

- Native macOS audio capture and model management.
- Multiple local ASR providers, including Parakeet and Whisper.
- Optional local AI enhancement.
- Audio and video file import through `MeetingTranscriptionService`.
- A basic meeting transcription view and persisted file history.
- FluidAudio as an existing Swift package dependency.

The current long-form path is still a utility rather than a conversation
workspace:

- `MeetingTranscriptionService` divides long recordings into 20-minute chunks
  and concatenates plain strings.
- `ASRTranscriptionResult` exposes text and confidence only, discarding timing
  data available from some providers.
- Whisper requests segment timestamps but does not return them to the app.
- File history stores compact Codable records rather than durable media-backed
  conversation documents.
- The current UI displays a result but does not provide synchronized editing,
  speaker management, or navigation.

## Target Experience

Opening the main window should default to a `Conversations` workspace while
global dictation remains available from the menu bar.

The workspace should contain:

- A library sidebar with search, folders, tags, and processing state.
- A central transcript editor organized by speaker and timestamp.
- An optional inspector for summary, outline, decisions, action items,
  chapters, highlights, and conversation questions.
- Persistent playback controls with speed, seek, skip, and waveform or
  timeline context.

Primary workflows:

1. `Record` captures microphone and selected system audio locally.
2. `Import` creates a durable conversation immediately and processes it in the
   background.
3. Live text is clearly provisional. Stopping a recording starts a higher
   quality alignment and diarization pass without blocking review.
4. Clicking transcript text seeks playback; playback highlights the active
   segment or word.
5. Users can rename speakers, correct text, split and merge segments,
   highlight passages, and add notes.
6. Search results include context and jump to the exact matching timestamp.

## Core Architecture

### Separate Conversation Domain

Add a dedicated `Conversations` domain instead of expanding dictation history
into long-form documents. Dictation and conversations have different storage,
editing, lifecycle, and performance requirements.

The central architectural rule is that segments, words, timestamps, speakers,
audio, edits, generated notes, and indexes are durable local data. Rendered
plain text is only one view or export of that data.

### Persistence

Use SQLite through GRDB with schema migrations and FTS5. Store conversation
media under:

```text
Application Support/FluidVoice/Conversations/<conversation-id>/
```

Suggested records:

- `Conversation`: title, dates, duration, language, state, transcript revision.
- `MediaAsset`: source type, local path, format, track role, checksum, duration.
- `Speaker`: stable ID, display name, color, optional local voice profile.
- `TranscriptSegment`: start/end, speaker, recognized text, edited text,
  confidence, processing state.
- `TimedWord`: segment, start/end, recognized/edited token, confidence.
- `Annotation`: highlights, bookmarks, notes, and optional local comments.
- `GeneratedArtifact`: summary, outline, chapters, decisions, action items, and
  source transcript revision.
- `ProcessingJob`: stage, progress, attempts, error, and resume metadata.

Preserve recognized and edited text separately. Increment the conversation's
transcript revision whenever transcript content or speaker attribution changes.
Generated artifacts and indexes should record their source revision and become
stale when necessary.

### Timed ASR Contract

Keep the existing lightweight `TranscriptionProvider` contract for dictation.
Add a `TimedTranscriptionProvider` contract for conversations that returns:

- Segment and optional word boundaries.
- Start and end times.
- Confidence.
- Detected language.
- Timing precision and provider metadata.

The processing pipeline should be:

```text
capture/import
  -> normalize
  -> VAD and overlapping chunks
  -> timed ASR
  -> diarization
  -> speaker/timestamp alignment
  -> persistence
  -> FTS indexing
  -> local intelligence
```

Use overlapping short chunks with deterministic stitching instead of
concatenating 20-minute blocks. Providers without word timing may fall back to
segment timing, with the reduced precision represented explicitly.

### Capture

Use a Core Audio process tap for system output and the existing microphone path
for local speech. Record synchronized source tracks separately and produce a
playback mix. Separate tracks reduce echo and duplicate speech problems and can
improve speaker attribution.

Capture must support:

- Microphone only, system audio only, and combined capture.
- Selection of a system process or appropriate output scope.
- Permission education and recovery.
- Pause and resume.
- Incremental, crash-tolerant file writes.
- Recovery of interrupted recordings at next launch.
- Explicit source and recording indicators.

### Speaker Diarization

Evaluate FluidAudio's local diarization implementations before adding another
runtime:

- Use the offline VBx pipeline as the initial candidate for imported and
  finalized recordings.
- Evaluate streaming diarization only for provisional live labels.
- Reconcile the currently pinned FluidAudio fork with upstream APIs before UI
  work depends on them.
- Store anonymous speaker IDs separately from user-assigned names so rerunning
  diarization does not silently destroy edits.

### Local Intelligence

Add a `ConversationIntelligenceProvider` separate from dictation
post-processing. The default should be a managed on-device model. Local
Ollama/LM Studio endpoints can be optional, but Local Conversations should not
expose cloud providers.

For long transcripts, use token-aware hierarchical processing:

1. Summarize timestamped chunks into grounded intermediate notes.
2. Merge notes into a structured conversation summary.
3. Retain source segment IDs for every chapter, decision, and action item.
4. Omit unsupported claims rather than generating ungrounded output.

Generated outputs should include:

- Brief summary.
- Detailed outline.
- Timestamped chapters.
- Decisions.
- Action items with owner and due date only when supported by the transcript.
- Questions over the current conversation with timestamp citations.

## Delivery Plan

### Phase 0: Feasibility Spike (1 Week)

- Expose and compare timed output from Parakeet and Whisper.
- Run upstream FluidAudio diarization against two-to-four-speaker fixtures.
- Capture microphone and system audio continuously for at least 60 minutes.
- Measure memory, thermal behavior, processing speed, timestamp drift, WER, and
  diarization error rate on the oldest supported Apple Silicon hardware.
- Test the current FluidAudio fork's path to upstream diarization support.
- Produce an ADR selecting the ASR contract, diarizer, capture API, storage
  format, baseline hardware, and initial quality thresholds.

Exit criterion: every high-risk subsystem has a measured go/no-go result.

### Phase 1: Data Foundation (2 Weeks)

- Add GRDB, migrations, repositories, and transaction boundaries.
- Add conversation package and media lifecycle management.
- Add processing jobs with cancellation, retry, and crash resumption.
- Introduce structured timed-ASR contracts and adapters.
- Add FTS indexing.
- Add autosave, deletion, backup/export, and storage accounting.
- Migrate existing file transcripts into basic conversation records without
  inventing missing timestamps.

Exit criterion: a structured conversation survives app restart, migration,
editing, deletion, and backup restoration.

### Phase 2: Imported-Media MVP (3 Weeks)

- Replace Meeting Transcription with the conversation library and editor.
- Add drag-and-drop and file-picker import.
- Add processing progress, cancellation, retry, and error recovery.
- Add audio playback, speed control, seek, and active text highlighting.
- Add speaker rename, transcript correction, segment split/merge, and
  find/replace.
- Add timestamp-aware search within a conversation.
- Preserve edits when reprocessing speaker attribution.

Exit criterion: a user can import a multi-speaker recording, correct it while
listening, close the app, reopen it, and continue from the same state.

### Phase 3: Local Meeting Capture (3 Weeks)

- Add prominent recording controls to the conversation workspace.
- Add microphone and system-audio source selection.
- Add permissions and actionable failure states.
- Add elapsed time, recording level, pause/resume, and disk-space warnings.
- Add live provisional transcript updates.
- Add interrupted-recording recovery.
- Reconcile provisional output with final ASR and diarization while preserving
  user edits and annotations.

Exit criterion: record and finalize a two-hour Zoom, Meet, or Teams call without
a bot, cloud service, drift, or data loss.

### Phase 4: Intelligence, Organization, and Export (2-3 Weeks)

- Add local summaries, outlines, chapters, decisions, and action items.
- Add timestamp-cited conversation questions.
- Add summary regeneration and stale-state handling after edits.
- Add folders, tags, highlights, bookmarks, and global search.
- Add Markdown, TXT, JSON, SRT, and VTT export.
- Add configurable subtitle line length, duration, and line count.

Exit criterion: every generated claim can navigate to supporting transcript
evidence, and common editing/export workflows work without network access.

### Phase 5: Beta Hardening (2 Weeks)

- Add multi-hour soak and interruption tests.
- Handle corrupt and partially supported media.
- Add model and storage management.
- Complete accessibility and keyboard navigation.
- Prepare UI strings for localization.
- Tune editor virtualization and database queries for large libraries.
- Add a visible privacy audit that confirms no network dependency.

Exit criterion: the release gates below pass on supported hardware.

## MVP Boundary

The first public version should include:

- Local record and import.
- Time-synchronized transcript playback and editing.
- Speaker diarization and naming.
- Local conversation and library search.
- Local summaries, decisions, and action items with citations.
- Text, JSON, SRT, and VTT export.
- Crash-safe recording and resumable processing.

Defer:

- Cloud meeting bots.
- Shared web links.
- Real-time multi-user collaboration.
- Team administration and centralized billing.
- CRM and project-management integrations.
- Mobile or cross-device sync.
- Automated translation.

Possible later local additions include EventKit meeting reminders, custom
speaker voice profiles, batch transcription, downloaded translation packs, and
an expanded localhost automation API.

## Release Gates

### Privacy

- Audio, transcript text, prompts, embeddings, speaker profiles, and generated
  notes never leave the Mac.
- A Local-Only mode disables analytics and rejects non-loopback AI endpoints.
- Network behavior is covered by an automated or repeatable privacy audit.
- Model downloads are checksummed, resumable, removable, and optionally
  side-loadable for offline installations.

### Reliability

- A three-hour recording survives pause, sleep interruption, app restart, and
  resumed processing without data loss.
- Interrupted media and database writes are recoverable or clearly quarantined.
- Deleting a conversation removes all related media, indexes, and derived data.

### Quality

- Playback/transcript drift remains below 100 ms over two hours.
- Clicking a timed word or segment seeks accurately.
- A checked-in fixture corpus measures WER by language/provider and
  diarization error rate for clean, noisy, overlapping, and remote-call audio.
- Generated outputs cite source segments and omit unsupported action items.

### Performance

- Search returns timestamped results in under 100 ms for a representative
  1,000-conversation library.
- The editor remains responsive for transcripts lasting at least four hours.
- Processing performance, memory, and thermal limits are documented by model
  and baseline hardware class.

## Primary Risks

- Diarization quality during overlap, crosstalk, and poor remote audio.
- Timestamp consistency across ASR providers.
- Echo and duplicate speech when microphone and system audio are mixed.
- Data corruption or unusable media after long-recording interruption.
- Local LLM latency and memory pressure on 8 GB Macs.
- Reconciling the existing FluidAudio fork with upstream diarization changes.
- Preserving user edits when final processing replaces provisional segments.

Phase 0 must measure these risks before the editor and intelligence UI expand.

## Estimate

The expected implementation is 13-14 engineering weeks for one experienced
macOS engineer, or roughly 9-11 weeks with two engineers after the feasibility
spike, assuming the FluidAudio fork can absorb upstream diarization cleanly.

## Research Sources

- [Otter Conversation Page](https://help.otter.ai/hc/en-us/articles/5093228433687-Conversation-Page-Overview)
- [Otter speaker identification](https://help.otter.ai/hc/en-us/articles/360048465453-Tagging-speaker-names-in-a-conversation)
- [Otter exports](https://help.otter.ai/hc/en-us/articles/360047733634-Export-conversations)
- [Sonix transcription and editor](https://sonix.ai/features/automated-transcription)
- [Sonix organization and search](https://sonix.ai/features/organize-and-search)
- [Sonix summaries](https://sonix.ai/features/automated-summaries)
- [Sonix subtitles](https://sonix.ai/features/automated-subtitles)
- [Apple Core Audio process taps](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps)
- [FluidAudio diarization](https://github.com/FluidInference/FluidAudio/blob/main/Documentation/Diarization/GettingStarted.md)
- [FluidAudio offline diarization](https://docs.fluidinference.com/diarization/offline-pipeline)

## Immediate Next Action

Run the one-week feasibility spike and commit its measurements and decisions as
an ADR before beginning the full implementation.
