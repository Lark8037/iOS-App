//
//  StandardOutputCapture.swift
//  Windscribe
//
//  Created by Andre Fonseca on 2026-11-17.
//  Copyright © 2026 Windscribe. All rights reserved.
//

import Foundation

/// Sends this process's stdout and stderr to the log, one record per line. Go code in PacketTunnel (the WStunnel
/// proxy) writes its log lines to stdout and its panic and fatal messages to stderr, which would otherwise be lost.
/// When the process calls `exit()`, what is left in the pipes is logged and the log is flushed first, so the reason
/// for the exit reaches the debug log.
final class StandardOutputCapture: @unchecked Sendable {
    // MARK: - Properties

    // `exit()` handlers are C functions without context, so the capture the handler drains is kept here.
    nonisolated(unsafe) private static var active: StandardOutputCapture?

    private let logger: FileLogger
    private let outputDescriptor: Int32
    private let errorDescriptor: Int32
    // Every stored property below is only used on this queue.
    private let queue = DispatchQueue(label: "com.windscribe.logging.standard-output", qos: .utility)
    private var streams: [Stream] = []

    // MARK: - Initialization

    /// Tests pass their own descriptors; the extension captures the real stdout and stderr.
    init(logger: FileLogger, outputDescriptor: Int32 = STDOUT_FILENO, errorDescriptor: Int32 = STDERR_FILENO) {
        self.logger = logger
        self.outputDescriptor = outputDescriptor
        self.errorDescriptor = errorDescriptor
    }

    // MARK: - Methods

    /// Starts capturing. Calling it again does nothing.
    func start() {
        queue.sync {
            guard streams.isEmpty else { return }
            capture(outputDescriptor, splitter: StandardOutputLineSplitter(module: "stdout", level: .info))
            capture(errorDescriptor, splitter: StandardOutputLineSplitter(module: "stderr", level: .error))
            guard !streams.isEmpty, outputDescriptor == STDOUT_FILENO, Self.active == nil else { return }
            Self.active = self
            atexit { StandardOutputCapture.active?.drainBeforeExit() }
        }
    }

    /// Logs what is left in the pipes and flushes the log. The exit handler calls it.
    func drainBeforeExit() {
        queue.sync {
            for stream in streams {
                // Don't wait for writers that are still running: read only what is already in the pipe.
                _ = fcntl(stream.descriptor, F_SETFL, fcntl(stream.descriptor, F_GETFL) | O_NONBLOCK)
                while read(stream, flushImmediately: true) == .read {}
                if let line = stream.splitter.finish() {
                    log(line, flushImmediately: true)
                }
            }
        }
        logger.logE("StandardOutputCapture", "The process is exiting (exit() was called).", flushImmediately: true)
    }

    // MARK: - Private Methods

    private func capture(_ descriptor: Int32, splitter: StandardOutputLineSplitter) {
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { return }
        let (readEnd, writeEnd) = (ends[0], ends[1])
        guard dup2(writeEnd, descriptor) != -1 else {
            close(readEnd)
            close(writeEnd)
            return
        }
        close(writeEnd)

        let stream = Stream(descriptor: readEnd, splitter: splitter)
        let source = DispatchSource.makeReadSource(fileDescriptor: readEnd, queue: queue)
        source.setEventHandler { [weak self, weak source] in
            guard let self, read(stream) == .ended else { return }
            source?.cancel()
        }
        source.setCancelHandler { close(readEnd) }
        stream.source = source
        streams.append(stream)
        source.resume()
    }

    // Reads what is available on `stream` and logs its complete lines.
    private func read(_ stream: Stream, flushImmediately: Bool = false) -> ReadResult {
        var buffer = [UInt8](repeating: 0, count: 4096)
        let count = Darwin.read(stream.descriptor, &buffer, buffer.count)
        if count < 0 && errno == EAGAIN {
            return .empty
        }
        guard count > 0 else {
            if let line = stream.splitter.finish() {
                log(line, flushImmediately: flushImmediately)
            }
            return .ended
        }
        for line in stream.splitter.append(Data(buffer[0..<count])) {
            log(line, flushImmediately: flushImmediately)
        }
        return .read
    }

    private func log(_ line: StandardOutputLineSplitter.Line, flushImmediately: Bool) {
        switch line.level {
        case .error:
            logger.logE(line.module, line.message, flushImmediately: flushImmediately)
        case .debug, .info:
            logger.logI(line.module, line.message, flushImmediately: flushImmediately)
        }
    }
}

// MARK: - Stream

extension StandardOutputCapture {
    private enum ReadResult {
        case read
        case empty
        case ended
    }

    // One captured descriptor: the read end of its pipe and the line being assembled. Only used on `queue`.
    private final class Stream {
        let descriptor: Int32
        var splitter: StandardOutputLineSplitter
        var source: DispatchSourceRead?

        init(descriptor: Int32, splitter: StandardOutputLineSplitter) {
            self.descriptor = descriptor
            self.splitter = splitter
        }
    }
}
