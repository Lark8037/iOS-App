# Connection characterization test synchronization

- Trace `ConnectionOrchestrator.enableConnection` through its main-actor Task, the mock's dispatched publisher failure, `.receive(on: DispatchQueue.main)`, `handleErrors`, and the asynchronous `onProtocolFail` call before diagnosing missing UI events. No intentional delay exists in that error-classification path; the separate reachability delay is irrelevant.
- Do not treat an ignored short polling deadline as proof of a missing production event. Compare the same source to the target and inspect native trace timing alongside concurrent main-actor rendering tests. Correlation with rendering is not proof of the exact scheduler ordering.
- Register a buffered outcome observer before invoking the real `enableConnection`, retain its cancellable until assertions complete, and bound the wait with an explicit failure diagnostic. A timeout must not become a successful nil/no-failover result.
- For account-banned negative coverage, first observe the real `.error(.accountLimitation)` status, then retain the no-event/no-failover observation window. Otherwise a connection task that never ran can falsely pass.
- Use test-only mock outcome callbacks for asynchronous failover observation rather than adding completion machinery to production for test convenience. Preserve all concrete trigger and failover assertions.
- Exercise delayed error delivery beyond the obsolete deadline for UI-trigger, failover, and silent-account-ban paths. Run the suite locally (`xcodebuild test -only-testing:`), ideally repeated, then confirm at exact-head CI.
