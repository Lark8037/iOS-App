//
//  SegmentedLogWriter.swift
//  Windscribe
//
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation
import os

final class SegmentedLogWriter: LogWriting, @unchecked Sendable {
    // MARK: - Properties

    private let queue = DispatchQueue(
        label: "com.windscribe.logging.segmented-writer",
        qos: .utility
    )
    private let queueKey = DispatchSpecificKey<Bool>()
    private let pendingSlots: DispatchSemaphore
    private let now: @Sendable () -> TimeInterval
    private let codec: any LogRecordCoding
    private let segments: any LogSegmentWriting
    private let messagePolicy: LogMessagePolicy
    private let batchFlushInterval: TimeInterval
    private let batchMaximumCount: Int
    private let batchMaximumBytes: Int
    private let bucketDuration: TimeInterval
    private let retentionDuration: TimeInterval
    private let maximumSegmentBytes: Int
    private let maximumStoredBytes: Int

    private var timer: DispatchSourceTimer?
    private var buffer: [LogRecord] = []
    private var bufferedBytes = 0
    private var activeSegment: LogSegment?
    private var activeSegmentBytes = 0
    // Records lost since storage stopped accepting writes, and when that started. Reported once a write succeeds.
    private var droppedRecordCount = 0
    private var storageUnavailableSince: TimeInterval?
    // Reaches the unified log, which works when our own files can't be written.
    private let storageDiagnostics = os.Logger(subsystem: "com.windscribe.logging", category: "SegmentedLogWriter")

#if DEBUG
    private var burstWarningHandler: (@Sendable (Int) -> Void)?
    private var burstMaximumRecords = DebugLogBurst.maximumRecords
    private var burstWindowDuration = DebugLogBurst.windowDuration
    private var burstWarningCooldown = DebugLogBurst.warningCooldown
    private var burstWindowStart: TimeInterval?
    private var burstRecordCount = 0
    private var lastBurstWarningTime: TimeInterval?
#endif

    // MARK: - Lifecycle

    init(
        now: @escaping @Sendable () -> TimeInterval,
        codec: any LogRecordCoding,
        segments: any LogSegmentWriting,
        messagePolicy: LogMessagePolicy = LogMessagePolicy(),
        batchFlushInterval: TimeInterval = 10,
        batchMaximumCount: Int = 50,
        batchMaximumBytes: Int = 10_000,
        pendingMaximumCount: Int = 200,
        // Segments rotate across one-hour time buckets by default.
        bucketDuration: TimeInterval = 60 * 60,
        retentionDuration: TimeInterval = LogRetention.duration,
        maximumSegmentBytes: Int = LogStorageBudget.maximumSegmentBytes,
        maximumStoredBytes: Int = LogStorageBudget.maximumBytesPerProcess
    ) {
        self.now = now
        self.codec = codec
        self.segments = segments
        self.messagePolicy = messagePolicy
        self.batchFlushInterval = batchFlushInterval
        self.batchMaximumCount = batchMaximumCount
        self.batchMaximumBytes = batchMaximumBytes
        pendingSlots = DispatchSemaphore(value: max(1, pendingMaximumCount))
        self.bucketDuration = bucketDuration
        self.retentionDuration = retentionDuration
        let minimumSegmentBytes = codec.segmentHeader.count + 4 + codec.maximumRecordPayloadBytes
        self.maximumSegmentBytes = max(minimumSegmentBytes, maximumSegmentBytes)
        self.maximumStoredBytes = max(self.maximumSegmentBytes, maximumStoredBytes)

        queue.setSpecific(key: queueKey, value: true)
        startTimer()
        queue.async { [weak self] in
            guard let self else { return }
            self.maintainSegments(
                at: self.now(),
                retainingAtMost: self.maximumStoredBytes
            )
        }
    }

    deinit {
        timer?.setEventHandler {}
        timer?.cancel()

        if DispatchQueue.getSpecific(key: queueKey) != nil {
            flushLocked()
        } else {
            queue.sync {
                flushLocked()
            }
        }
    }

    // MARK: - LogWriting

    func log(_ level: LogLevel, module: String, message: String) {
        log(level, module: module, message: message, flushImmediately: false)
    }

    func log(
        _ level: LogLevel,
        module: String,
        message: String,
        flushImmediately: Bool
    ) {
        enqueue(
            LogRecord(
                timestamp: now(),
                level: level,
                module: module,
                message: message
            ),
            flushImmediately: flushImmediately
        )
    }

    func log(_ record: LogRecord, flushImmediately: Bool = false) {
        enqueue(record, flushImmediately: flushImmediately)
    }

    func flush() async {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                self?.flushLocked()
                continuation.resume()
            }
        }
    }

    /// Discards buffered records, forgets the active segment and removes this process's segments.
    /// `removeOtherLogs` runs on the writer queue afterwards, so no new record can be appended in between.
    func clear(removingOtherLogs removeOtherLogs: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume()
                    return
                }

                self.buffer.removeAll(keepingCapacity: true)
                self.bufferedBytes = 0
                self.activeSegment = nil
                self.activeSegmentBytes = 0

                var firstError: Error?
                do {
                    try self.segments.removeAllSegments()
                } catch {
                    firstError = error
                }
                do {
                    try removeOtherLogs()
                } catch {
                    firstError = firstError ?? error
                }

                if let firstError {
                    continuation.resume(throwing: firstError)
                } else {
                    continuation.resume()
                }
            }
        }
    }

#if DEBUG
    func setBurstWarningHandler(
        maximumRecords: Int = DebugLogBurst.maximumRecords,
        windowDuration: TimeInterval = DebugLogBurst.windowDuration,
        warningCooldown: TimeInterval = DebugLogBurst.warningCooldown,
        handler: @escaping @Sendable (Int) -> Void
    ) {
        queue.sync {
            burstMaximumRecords = max(1, maximumRecords)
            burstWindowDuration = max(0.001, windowDuration)
            burstWarningCooldown = max(burstWindowDuration, warningCooldown)
            burstWarningHandler = handler
        }
    }
#endif

    // MARK: - Private Methods

    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(
            deadline: .now() + batchFlushInterval,
            repeating: batchFlushInterval
        )
        timer.setEventHandler { [weak self] in
            self?.flushLocked()
        }
        timer.resume()
        self.timer = timer
    }

    private func enqueue(_ record: LogRecord, flushImmediately: Bool) {
        guard pendingSlots.wait(timeout: .now()) == .success else { return }

        let maximumMessageBytes = codec.maximumMessageBytes(module: record.module)
        guard maximumMessageBytes > 0 else {
            pendingSlots.signal()
            return
        }

        let normalizedRecord = LogRecord(
            timestamp: record.timestamp,
            level: record.level,
            module: record.module,
            message: messagePolicy.normalize(
                record.message,
                fitting: maximumMessageBytes
            )
        )

        if flushImmediately {
            defer { pendingSlots.signal() }
            if DispatchQueue.getSpecific(key: queueKey) != nil {
                addLocked(normalizedRecord, flushImmediately: true)
            } else {
                queue.sync {
                    addLocked(normalizedRecord, flushImmediately: true)
                }
            }
            return
        }

        let slots = pendingSlots
        queue.async { [weak self] in
            defer { slots.signal() }
            self?.addLocked(
                normalizedRecord,
                flushImmediately: false
            )
        }
    }

    private func addLocked(_ normalizedRecord: LogRecord, flushImmediately: Bool) {
#if DEBUG
        detectBurstLocked(at: now())
#endif
        buffer.append(normalizedRecord)
        bufferedBytes += normalizedRecord.module.utf8.count
        bufferedBytes += normalizedRecord.message.utf8.count
        bufferedBytes += 16

        if flushImmediately ||
            buffer.count >= batchMaximumCount ||
            bufferedBytes >= batchMaximumBytes {
            flushLocked()
        }
    }

#if DEBUG
    private func detectBurstLocked(at timestamp: TimeInterval) {
        guard timestamp.isFinite, let burstWarningHandler else { return }

        if let burstWindowStart,
           timestamp >= burstWindowStart,
           timestamp - burstWindowStart < burstWindowDuration {
            burstRecordCount += 1
        } else {
            burstWindowStart = timestamp
            burstRecordCount = 1
        }

        guard burstRecordCount > burstMaximumRecords else { return }
        if let lastBurstWarningTime,
           timestamp - lastBurstWarningTime < burstWarningCooldown {
            return
        }

        lastBurstWarningTime = timestamp
        burstWarningHandler(burstRecordCount)
    }
#endif

    private func flushLocked() {
        guard !buffer.isEmpty else { return }

        let records = buffer
        buffer.removeAll(keepingCapacity: true)
        bufferedBytes = 0

        var pendingData = Data()
        var pendingRecordCount = 0
        var pendingSegment: LogSegment?
        var wroteRecords = false
        var droppedRecords = 0
        var storageError: Error?

        func writePendingData() {
            guard let segment = pendingSegment, !pendingData.isEmpty else { return }
            do {
                try segments.append(pendingData, to: segment)
                wroteRecords = true
            } catch {
                // A failed append may leave a partial frame. Never append behind it.
                activeSegment = nil
                activeSegmentBytes = 0
                if appendToReplacementIfRemoved(pendingData, removedSegment: segment) {
                    wroteRecords = true
                } else {
                    droppedRecords += pendingRecordCount
                    storageError = error
                }
            }
            pendingData.removeAll(keepingCapacity: true)
            pendingRecordCount = 0
        }

        for record in records {
            guard record.timestamp.isFinite,
                  let encoded = try? codec.encode(record) else {
                continue
            }

            let bucketStart = floor(record.timestamp / bucketDuration) * bucketDuration
            let canReuseActiveSegment = activeSegment?.bucketStart == bucketStart &&
                activeSegmentBytes + encoded.count <= maximumSegmentBytes
            if !canReuseActiveSegment {
                writePendingData()
            }

            guard let segment = segment(
                for: record.timestamp,
                requiredBytes: encoded.count
            ) else {
                droppedRecords += 1
                continue
            }

            if pendingSegment?.url != segment.url {
                writePendingData()
                pendingSegment = segment
            }

            pendingData.append(encoded)
            pendingRecordCount += 1
            activeSegmentBytes += encoded.count
        }

        writePendingData()
        recordStorageOutcome(droppedRecords: droppedRecords, wroteRecords: wroteRecords, error: storageError)
    }

    /// Counts records that couldn't be written. On the first write that succeeds afterwards, logs how long storage
    /// was unavailable and how many records were lost, so a gap in the log is explained. Storage that is never
    /// writable (for example before the first unlock) only costs records, and the next flush tries again.
    private func recordStorageOutcome(droppedRecords: Int, wroteRecords: Bool, error: Error?) {
        if droppedRecords > 0 {
            if storageUnavailableSince == nil {
                storageUnavailableSince = now()
                let reason = error.map { String(describing: $0) } ?? "no segment could be created"
                storageDiagnostics.error("Log storage unavailable, dropping records: \(reason, privacy: .public)")
            }
            droppedRecordCount += droppedRecords
            return
        }
        guard wroteRecords, let unavailableSince = storageUnavailableSince else { return }
        let seconds = max(0, Int(now() - unavailableSince))
        let count = droppedRecordCount
        storageUnavailableSince = nil
        droppedRecordCount = 0
        storageDiagnostics.notice("Log storage available again after \(seconds) s; \(count) records dropped")
        buffer.append(
            LogRecord(
                timestamp: now(),
                level: .error,
                module: "FileLogger",
                message: "Log storage was unavailable for \(seconds) s; \(count) records dropped."
            )
        )
        flushLocked()
    }

    /// Another process (the host's Clear Logs action) can delete this process's active segment.
    /// A missing file cannot contain a partial frame, so write the batch once to a fresh segment.
    /// Returns whether the batch was written to the replacement.
    private func appendToReplacementIfRemoved(_ data: Data, removedSegment: LogSegment) -> Bool {
        guard !FileManager.default.fileExists(atPath: removedSegment.url.path),
              let replacement = try? segments.createSegment(
                bucketStart: removedSegment.bucketStart,
                sequence: removedSegment.sequence,
                header: codec.segmentHeader
              ) else {
            return false
        }

        activeSegment = replacement
        activeSegmentBytes = codec.segmentHeader.count
        do {
            try segments.append(data, to: replacement)
            activeSegmentBytes += data.count
            return true
        } catch {
            activeSegment = nil
            activeSegmentBytes = 0
            return false
        }
    }

    private func segment(
        for timestamp: TimeInterval,
        requiredBytes: Int
    ) -> LogSegment? {
        let bucketStart = floor(timestamp / bucketDuration) * bucketDuration
        if let activeSegment,
           activeSegment.bucketStart == bucketStart,
           activeSegmentBytes + requiredBytes <= maximumSegmentBytes {
            return activeSegment
        }

        maintainSegments(
            at: timestamp,
            retainingAtMost: maximumStoredBytes - maximumSegmentBytes
        )

        let offsetMicroseconds = max(0, (timestamp - bucketStart) * 1_000_000)
        let sequence = UInt32(
            min(Double(UInt32.max), floor(offsetMicroseconds))
        )

        guard let segment = try? segments.createSegment(
            bucketStart: bucketStart,
            sequence: sequence,
            header: codec.segmentHeader
        ) else {
            return nil
        }

        activeSegment = segment
        activeSegmentBytes = codec.segmentHeader.count
        return segment
    }

    private func maintainSegments(
        at timestamp: TimeInterval,
        retainingAtMost maximumBytes: Int
    ) {
        guard timestamp.isFinite else { return }
        try? segments.removeClosedSegments(
            olderThan: timestamp - retentionDuration,
            retainingAtMost: maximumBytes
        )
    }
}
