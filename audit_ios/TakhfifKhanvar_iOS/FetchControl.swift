import Foundation

/// کنترل مکث، ادامه و لغو؛ بررسی وضعیت در مرز هر صفحه یا دسته انجام می‌شود.
actor FetchControl {
    private var isPaused = false
    private var isCancelled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func pause() { isPaused = true }

    func resume() {
        isPaused = false
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume() }
    }

    func cancel() {
        isCancelled = true
        isPaused = false
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume() }
    }

    func checkpoint() async throws {
        if isCancelled { throw CancellationError() }
        if isPaused {
            await withCheckedContinuation { continuation in
                waiters.append(continuation)
            }
        }
        if isCancelled { throw CancellationError() }
    }
}
