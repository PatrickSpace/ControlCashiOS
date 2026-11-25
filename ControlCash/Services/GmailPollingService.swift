import Foundation

actor GmailPollingService {
    typealias Operation = @Sendable () async -> Void

    private var pollingTask: Task<Void, Never>?
    private var operationIsRunning = false
    private let interval: Duration
    private let errorBackoff: Duration

    init(intervalSeconds: TimeInterval, errorBackoffSeconds: TimeInterval = 30) {
        interval = .seconds(max(intervalSeconds, 1))
        errorBackoff = .seconds(max(errorBackoffSeconds, 1))
    }

    func start(operation: @escaping Operation) {
        guard pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.runIfIdle(operation)
                do {
                    try await Task.sleep(for: self.interval)
                } catch {
                    return
                }
            }
        }
    }

    func runManually(operation: @escaping Operation) async {
        await runIfIdle(operation)
    }

    func stop() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    func backoffAfterError() async {
        try? await Task.sleep(for: errorBackoff)
    }

    private func runIfIdle(_ operation: Operation) async {
        guard !operationIsRunning, !Task.isCancelled else { return }
        operationIsRunning = true
        await operation()
        operationIsRunning = false
    }
}
