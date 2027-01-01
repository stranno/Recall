# Recall milestones

0.0.2 adds the optional Telegram session, source selection, local diagnostics and signed updates. Connected device tests are pending.

| Version | Scope | Acceptance test |
| --- | --- | --- |
| 0.0.1 | Aves Libre foundation | Install alongside Aves and compare gallery, metadata, 360° and video on Android. |
| 0.0.2 | Isolated TDLib session | Authenticate, reconnect, select a private source and sign out without touching Relay or Replay. |
| 0.0.3 | RecallCatalogV1 with Enricher | Validate source, sender, size, hash and live message identity. Reimport a batch without duplicates. |
| 0.0.4 | Remote grid | Browse thumbnail packs with bounded cache and cancel stale work. |
| 0.0.5 | Original photos | Open a remote GPano sphere with capture date and projection intact. |
| 0.0.6 | Video | Seek across remote ranges and confirmed split boundaries. |
| 0.0.7 | Uploads | Send original documents and persist confirmed receipts before publishing metadata. |
| 0.0.8 | Folder backup | Detect new media in opted-in folders, exclude caches and reconcile after restart. |
| 0.0.9 | Recovery | Handle interrupted transfers, duplicate content and pending catalog or enrichment states. |
| 0.1.0 | Backup beta | Restore a test collection on a clean device. Local deletion must never implicitly delete a remote original. |

Enricher owns bulk imports and optional deeper inspection. Recall should catalog everyday captures independently. Both producers need stable IDs, independent revision sequences and conflict rules that retain manual corrections. Review Telegram API terms, dependency licenses and session security before distributing connected builds.

## Background work and 360° viewing

Preserve the local Aves path for ordinary, cropped and spherical images even when Enricher has never processed them. Optional desktop derivatives can improve quality. Missing or stale derivatives must fall back to the original. Consider opt-in home network enrichment after the catalog format stabilizes. Investigate pole filtering with test patterns separately from actual source detail in [issue 1](https://github.com/stranno/Recall/issues/1).

Future speculative work must yield to video, panorama interaction and fast scrolling. Measure the cold catalog and warm gallery separately before changing Aves scheduling.
