//
//  WSNetBridgeAPIType.swift
//  Windscribe
//
//  Created by Andre Fonseca on 19/02/2026.
//  Copyright © 2026 Windscribe. All rights reserved.
//

protocol WSNetBridgeAPIType {
    func setConnectedState(_ connected: Bool)
    func setIgnoreSslErrors(_ ignore: Bool)
    func hasSessionToken() -> Bool
    func setApiAvailableCallback(_ callback: @escaping (Bool) -> Void)
    func setCurrentNodeId(_ nodeId: Int32)

    func rotateIp() async throws -> (Int32, String)
    func pinIp(ip: String) async throws -> (Int32, String)
}

extension WSNetBridgeAPI: WSNetBridgeAPIType {
    func rotateIp() async throws -> (Int32, String) {
        return try await callAPIWithTimeout { completion in
            self.rotateIp(completion)
        }
    }

    func pinIp(ip: String) async throws -> (Int32, String) {
        return try await callAPIWithTimeout { completion in
            self.pinIp(ip, callback: completion)
        }
    }

    private func callAPIWithTimeout(apiCall: @escaping (@escaping (Int32, String) -> Void) -> WSNetCancelableCallback?) async throws -> (Int32, String) {
        try await BridgeCall.wait(timeoutNanoseconds: BridgeCall.timeoutNanoseconds, apiCall: apiCall)
    }
}

/// Waits for one WSNet BridgeAPI call. WSNet queues bridge requests one at a time, at least 2.1 s apart, each with its
/// own 5 s timeout, and fails them itself on a token failure or a disconnect. So the timeout here only covers a
/// callback that never comes, and has to outlast WSNet's longest legitimate wait.
enum BridgeCall {
    // Token fetch, the request in flight, the 2.1 s spacing and up to three 5 s sends when the node rate-limits.
    static let timeoutNanoseconds: UInt64 = 30_000_000_000

    static func wait(timeoutNanoseconds: UInt64,
                     apiCall: @escaping (@escaping (Int32, String) -> Void) -> WSNetCancelableCallback?) async throws -> (Int32, String) {
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(Int32, String), Error>) in
            var hasResumed = false
            var cancelableCallback: WSNetCancelableCallback?

            let timeoutTask = Task {
                try await Task.sleep(nanoseconds: timeoutNanoseconds)
                if !hasResumed {
                    hasResumed = true
                    cancelableCallback?.cancel()
                    let wsnetError = WSNetErrors.bridgeAPIError.error ?? Errors.noResponse
                    continuation.resume(throwing: wsnetError)
                }
            }

            cancelableCallback = apiCall { statusCode, message in
                if !hasResumed {
                    hasResumed = true
                    timeoutTask.cancel()
                    continuation.resume(returning: (statusCode, message))
                }
            }
        }
    }
}
