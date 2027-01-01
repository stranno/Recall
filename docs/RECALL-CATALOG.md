# RecallCatalogV1 · capture date pilot

Recall 0.0.5 scans one selected Telegram source at a time on request. The scanner handles ordinary photos, video messages and image or video documents. Only previews are downloaded for the grid. Media without compatible metadata remains browsable by message date. Data is kept in an Android no-backup database per account. Deselecting and saving excludes the source from every catalog and preview query. Its private rows remain available for reuse. Update scans down to the highest indexed message ID. Use a full scan to reconcile deletions. Clear thumbnails to refresh replaced previews. Clear the catalog before signing out if you want to remove all indexed names.

Each fresh scan starts from the newest message. A pause preserves the next cursor and staged rows. Resume continues from that cursor, so messages arriving during a scan may require another scan. Completion replaces the previous snapshot atomically. A fresh scan reads history again. Large histories can take time.

## Interoperability with future desktop producers

Enricher 0.1.11 only publishes Replay music catalogs. This pilot defines the first Recall consumer. It handles capture dates for original documents. It reads a catalog only when the posting sender is the current Telegram user, the message is unforwarded and the chat and actual topic match. Anonymous and channel-authored posts are excluded. The SHA-256 digest checks integrity. Do not rely on it for sender authentication.

- Use a supergroup. Use positive MTProto channel ID and raw topic ID (0 outside forums). The TDLib chat ID is -1000000000000 minus that positive ID.
- Upload a gzip document to the same topic as its originals. Maximum 512 KiB compressed, 1 MiB decompressed, 128 entries per batch.
- Compute lowercase hexadecimal SHA-256 over the exact UTF-8 JSON bytes before gzip. Take its first 24 characters for the filename.
- Filename pattern is `recall_catalog_v1_<chat>_<topic>_<prefix>.json.gz`.
- Caption must match `RecallCatalogV1 <chat> <topic> <sha256>` exactly.

Example payload with illustrative identifiers

```json
{"schema":"RecallCatalogV1","version":1,"source":{"chat":123456789,"topic":7},"entries":[{"message":42,"file":"Trip.jpg","bytes":5238123,"captured_unix":1681056000}]}
```

Message IDs are positive MTProto server IDs. Recall matches the corresponding TDLib message ID, topic, exact filename and byte length to the scanned media before displaying the capture timestamp. Use UTC seconds for known instants after 1970. Omit uncertain dates from the batch. The newest accepted record per message wins. A mismatched record falls back to the send date. This is a metadata association, not a byte-level verification of the original. Do not publish location or other sensitive metadata as part of this pilot.
