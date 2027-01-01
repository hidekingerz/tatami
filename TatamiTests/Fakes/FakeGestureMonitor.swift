import Funpon
import FunponGesture
@testable import Tatami

/// 何も監視しない `GestureMonitoring`。本物と同じく、始めると isRunning が true、止めると false になる。
@MainActor
final class FakeGestureMonitor: GestureMonitoring {
    var onProgress: (@MainActor ([GestureDirection]) -> Void)?
    var onGesture: (@MainActor (GestureEvent) -> Void)?
    var onEnded: (@MainActor () -> Void)?
    var onStopped: (@MainActor () -> Void)?

    private(set) var isRunning = false
    /// 投げた回も含む。
    private(set) var startCalls: [(GestureTrigger, Set<String>)] = []
    private(set) var stopCount = 0
    private(set) var pauseCalls: [GesturePauseReason] = []
    private(set) var resumeCalls: [GesturePauseReason] = []
    /// `startCalls` と同じ順の、長押しの時間。
    private(set) var holdDelays: [Duration] = []
    /// 入れておくと、start が投げる。
    var startError: GestureMonitor.StartError?

    func start(
        trigger: GestureTrigger, excludedBundleIDs: Set<String>, holdDelay: Duration
    ) throws(GestureMonitor.StartError) {
        startCalls.append((trigger, excludedBundleIDs))
        holdDelays.append(holdDelay)
        isRunning = false
        if let startError { throw startError }
        isRunning = true
    }

    func stop() {
        stopCount += 1
        isRunning = false
    }

    func pause(_ reason: GesturePauseReason) {
        pauseCalls.append(reason)
    }

    func resume(_ reason: GesturePauseReason) {
        resumeCalls.append(reason)
    }

    /// tap が死んだときの動き。本物は、自分で止まったあとに知らせる。
    func die() {
        isRunning = false
        onStopped?()
    }
}
