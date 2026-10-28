//
//  JSONLogExporter.swift
//  Windscribe
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

final class JSONLogFormatter: @unchecked Sendable {
    // MARK: - Properties

    private let lock = NSLock()
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()

    // MARK: - Internal Methods

    func format(_ record: LogRecord) -> String {
        lock.lock()
        let timestamp = dateFormatter.string(
            from: Date(timeIntervalSince1970: record.timestamp)
        )
        lock.unlock()
        return "{\"tm\": \(quoted(timestamp)), " +
            "\"lvl\": \(quoted(record.level.stringValue)), " +
            "\"mod\": \(quoted(record.module)), " +
            "\"msg\": \(quoted(record.message))}"
    }

    func timestamp(from value: String) -> TimeInterval? {
        lock.lock()
        defer { lock.unlock() }
        return dateFormatter.date(from: value)?.timeIntervalSince1970
    }

    // MARK: - Private Methods

    private func quoted(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }
}

struct JSONLogExporter: LogExporting, Sendable {
    // MARK: - Properties

    private let now: @Sendable () -> TimeInterval
    private let segments: any LogSegmentReading
    private let codec: any LogRecordCoding
    private let formatter: JSONLogFormatter
    private let metadata: any LogMetadataProviding
    private let exportDirectory: URL
    private let retentionDuration: TimeInterval
    private let readChunkBytes: Int
    private let openOutput: @Sendable (URL) throws -> FileHandle

    // MARK: - Initializer

    init(
        now: @escaping @Sendable () -> TimeInterval,
        segments: any LogSegmentReading,
        codec: any LogRecordCoding,
        formatter: JSONLogFormatter = JSONLogFormatter(),
        metadata: any LogMetadataProviding,
        exportDirectory: URL,
        retentionDuration: TimeInterval = LogRetention.duration,
        readChunkBytes: Int = 64 * 1024,
        openOutput: @escaping @Sendable (URL) throws -> FileHandle = { try FileHandle(forWritingTo: $0) }
    ) {
        self.now = now
        self.segments = segments
        self.codec = codec
        self.formatter = formatter
        self.metadata = metadata
        self.exportDirectory = exportDirectory
        self.retentionDuration = retentionDuration
        self.readChunkBytes = readChunkBytes
        self.openOutput = openOutput
    }

    // MARK: - LogExporting

    func exportLogs(for purpose: LogExportPurpose) async throws -> LogExportArtifact {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let exportTime = self.now()
                let exportCutoff = exportTime - purpose.duration(
                    retentionDuration: self.retentionDuration
                )
                let retentionCutoff = exportTime - self.retentionDuration
                do {
                    continuation.resume(
                        returning: try self.export(
                            at: exportTime,
                            newerThan: exportCutoff
                        )
                    )
                } catch {
                    continuation.resume(throwing: error)
                }
                self.scheduleCleanup(olderThan: retentionCutoff)
            }
        }
    }

    // MARK: - Private Methods

    private func export(
        at exportTime: TimeInterval,
        newerThan cutoff: TimeInterval
    ) throws -> LogExportArtifact {
        try FileManager.default.createDirectory(
            at: exportDirectory,
            withIntermediateDirectories: true
        )

        let outputURL = exportDirectory.appendingPathComponent(
            "windscribe-log-export-\(UUID().uuidString).json"
        )
        _ = FileManager.default.createFile(atPath: outputURL.path, contents: nil)

        do {
            let output = try openOutput(outputURL)
            defer { try? output.close() }

            var outputBuffer = Data()

            func flushOutputBuffer() throws {
                guard !outputBuffer.isEmpty else { return }
                try output.write(contentsOf: outputBuffer)
                outputBuffer.removeAll(keepingCapacity: true)
            }

            func append(_ record: LogRecord) throws {
                guard record.timestamp >= cutoff else { return }
                outputBuffer.append(
                    Data((formatter.format(record) + "\n").utf8)
                )
                if outputBuffer.count >= readChunkBytes {
                    try flushOutputBuffer()
                }
            }

            for legacyLogURL in try archivedLegacyLogFiles(newerThan: cutoff) {
                try readLegacyRecords(
                    from: legacyLogURL,
                    consume: append
                )
            }

            // The app and its extensions write separate segments concurrently. Merge them by
            // timestamp so one export reads as a single timeline; ties keep segment order.
            let cursors = try segments.segments(
                for: LogProcess.allCases,
                newerThan: cutoff
            ).compactMap { segment in
                LogSegmentCursor(
                    segment: segment,
                    segments: segments,
                    codec: codec,
                    readChunkBytes: readChunkBytes
                )
            }
            defer { cursors.forEach { $0.close() } }

            while let cursor = earliestCursor(in: cursors), let record = cursor.record {
                try append(record)
                cursor.advance()
            }

            try append(metadata.metadataRecord(at: exportTime))
            try flushOutputBuffer()
            try output.close()

            return LogExportArtifact(
                url: outputURL,
                contentType: "application/x-ndjson"
            )
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
    }

    private func earliestCursor(in cursors: [LogSegmentCursor]) -> LogSegmentCursor? {
        var earliest: LogSegmentCursor?
        for cursor in cursors {
            guard let record = cursor.record else { continue }
            if let earliestRecord = earliest?.record, earliestRecord.timestamp <= record.timestamp {
                continue
            }
            earliest = cursor
        }
        return earliest
    }

    private func archivedLegacyLogFiles(
        newerThan cutoff: TimeInterval
    ) throws -> [URL] {
        try LegacyLogArchive.files(in: exportDirectory).filter { url in
            guard let archiveTimestamp = LegacyLogArchive.timestamp(from: url) else {
                return true
            }
            return archiveTimestamp > cutoff
        }
    }

    private func scheduleCleanup(olderThan cutoff: TimeInterval) {
        DispatchQueue.global(qos: .utility).async {
            try? self.segments.removeClosedSegments(olderThan: cutoff)
            guard let legacyFiles = try? LegacyLogArchive.files(
                in: self.exportDirectory
            ) else {
                return
            }
            for url in legacyFiles {
                guard let timestamp = LegacyLogArchive.timestamp(from: url),
                      timestamp <= cutoff else {
                    continue
                }
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    private func readLegacyRecords(
        from url: URL,
        consume: (LogRecord) throws -> Void
    ) throws {
        guard let input = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? input.close() }

        guard let snapshotLength = try? input.seekToEnd(),
              snapshotLength <= UInt64(Int.max) else { return }
        guard (try? input.seek(toOffset: 0)) != nil else { return }

        let maximumLegacyLineBytes = 1024 * 1024
        var line = Data()
        var droppingLine = false
        var remainingBytes = Int(snapshotLength)

        func processLine() throws {
            defer {
                line.removeAll(keepingCapacity: true)
                droppingLine = false
            }
            guard !droppingLine,
                  !line.isEmpty,
                  let object = try? JSONSerialization.jsonObject(with: line),
                  let values = object as? [String: String],
                  let timestampString = values["tm"],
                  let timestamp = formatter.timestamp(from: timestampString),
                  let module = values["mod"],
                  let message = values["msg"] else {
                return
            }

            try consume(
                LogRecord(
                    timestamp: timestamp,
                    level: LogLevel(stringValue: values["lvl"] ?? "") ?? .info,
                    module: module,
                    message: message
                )
            )
        }

        while remainingBytes > 0 {
            guard let chunk = try? input.read(upToCount: min(readChunkBytes, remainingBytes)),
                  !chunk.isEmpty else { break }
            remainingBytes -= chunk.count

            for byte in chunk {
                if byte == 0x0A {
                    try processLine()
                } else if !droppingLine {
                    if line.count < maximumLegacyLineBytes {
                        line.append(byte)
                    } else {
                        droppingLine = true
                    }
                }
            }
        }
        try processLine()
    }
}

// Reads one segment's records in stored order, one chunk at a time, up to the length
// captured when the cursor opens.
private final class LogSegmentCursor {
    // MARK: - Properties

    private let input: FileHandle
    private let codec: any LogRecordCoding
    private let readChunkBytes: Int

    private(set) var record: LogRecord?

    private var buffer = Data()
    private var remainingBytes: Int
    private var isClosed = false

    // MARK: - Initializer

    init?(
        segment: LogSegment,
        segments: any LogSegmentReading,
        codec: any LogRecordCoding,
        readChunkBytes: Int
    ) {
        guard let input = try? segments.open(segment) else { return nil }

        guard let snapshotLength = try? input.seekToEnd(),
              snapshotLength >= UInt64(codec.segmentHeader.count),
              snapshotLength <= UInt64(Int.max),
              (try? input.seek(toOffset: 0)) != nil,
              let header = try? input.read(upToCount: codec.segmentHeader.count),
              header == codec.segmentHeader else {
            try? input.close()
            return nil
        }

        self.input = input
        self.codec = codec
        self.readChunkBytes = readChunkBytes
        remainingBytes = Int(snapshotLength) - header.count
        advance()
    }

    // MARK: - Internal Methods

    func advance() {
        record = nextRecord()
        if record == nil {
            close()
        }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        try? input.close()
    }

    // MARK: - Private Methods

    private func nextRecord() -> LogRecord? {
        while true {
            let result: LogRecordDecodeResult = buffer.isEmpty ? .incomplete : codec.decodeNext(from: buffer)
            switch result {
            case let .record(record, consumedBytes):
                buffer.removeFirst(consumedBytes)
                return record
            case let .invalid(consumedBytes):
                buffer.removeFirst(consumedBytes)
            case .incomplete:
                // An incomplete final record is intentionally ignored. A later export can
                // read it after an active writer completes the append.
                guard remainingBytes > 0,
                      let chunk = try? input.read(upToCount: min(readChunkBytes, remainingBytes)),
                      !chunk.isEmpty else { return nil }
                remainingBytes -= chunk.count
                buffer.append(chunk)
            case .invalidHeader:
                return nil
            }
        }
    }
}
