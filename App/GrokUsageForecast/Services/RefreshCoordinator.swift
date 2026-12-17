import AppKit
import Foundation
import GrokUsageForecast
import Network

final class RefreshCoordinator: NSObject {
    private(set) var machine: RefreshMachine
    // RefreshMachine only writes these inside recordSuccess. Keep copies so a
    // restored validator is sent on the next request.
    private(set) var eTag: String?
    private(set) var lastModified: String?
    var onFire: (() -> Void)?
    var onPhaseChange: ((RefreshMachine.Phase) -> Void)?

    private var timer: Timer?
    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "grok-usage-forecast.network")
    private var wasSatisfied: Bool?
    private var isWatchingNetwork = false

    init(interval: RefreshInterval) {
        machine = RefreshMachine(now: Date(), interval: interval, unit: Self.jitterUnit())
        super.init()
        observePower()
    }

    func startNetworkWatch() {
        guard !isWatchingNetwork else { return }
        isWatchingNetwork = true
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            DispatchQueue.main.async {
                self?.handlePath(satisfied)
            }
        }
        pathMonitor.start(queue: pathQueue)
    }

    func prepareManualRefresh() {
        machine.clearBackoff(at: Date())
        timer?.invalidate()
        timer = nil
        publishPhase()
    }

    func restoreValidators(eTag: String?, lastModified: String?) {
        self.eTag = eTag
        self.lastModified = lastModified
    }

    func updateValidators(eTag: String?, lastModified: String?) {
        if let eTag {
            self.eTag = eTag
        }
        if let lastModified {
            self.lastModified = lastModified
        }
    }

    func recordSuccess() {
        machine.recordSuccess(
            at: Date(),
            unit: Self.jitterUnit(),
            etag: eTag,
            lastModified: lastModified
        )
        publishPhase()
        armTimer()
    }

    func recordRateLimited() {
        machine.recordRateLimited(at: Date(), unit: Self.jitterUnit())
        publishPhase()
        armTimer()
    }

    func recordServerError() {
        machine.recordServerError(at: Date(), unit: Self.jitterUnit())
        publishPhase()
        armTimer()
    }

    func recordFailure() {
        machine.recordFailure(at: Date(), unit: Self.jitterUnit())
        publishPhase()
        armTimer()
    }

    func replaceInterval(_ interval: RefreshInterval) {
        machine = RefreshMachine(now: Date(), interval: interval, unit: Self.jitterUnit())
        publishPhase()
        armTimer()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    static func jitterUnit() -> Double {
        Double.random(in: 0..<1)
    }

    private func handlePath(_ satisfied: Bool) {
        let previous = wasSatisfied
        wasSatisfied = satisfied
        guard NetworkRefreshGate.shouldRefresh(previousSatisfied: previous, nowSatisfied: satisfied) else {
            return
        }
        onFire?()
    }

    private func publishPhase() {
        onPhaseChange?(machine.phase)
    }

    private func armTimer() {
        timer?.invalidate()
        timer = nil
        guard let date = fireDate(for: machine.phase) else { return }
        let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            self?.onFire?()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func fireDate(for phase: RefreshMachine.Phase) -> Date? {
        switch phase {
        case .scheduled(let date):
            return date
        case .backingOff(let until, _):
            return until
        case .pausedSleep, .pausedLocked:
            return nil
        }
    }

    private func observePower() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self,
            selector: #selector(willSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        workspace.addObserver(
            self,
            selector: #selector(didWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(
            self,
            selector: #selector(didLock),
            name: Notification.Name("com.apple.screenIsLocked"),
            object: nil
        )
        distributed.addObserver(
            self,
            selector: #selector(didUnlock),
            name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )
    }

    @objc private func willSleep() {
        DispatchQueue.main.async { [weak self] in
            self?.pauseForSleep()
        }
    }

    @objc private func didWake() {
        DispatchQueue.main.async { [weak self] in
            self?.resumeFromWake()
        }
    }

    @objc private func didLock() {
        DispatchQueue.main.async { [weak self] in
            self?.pauseForLock()
        }
    }

    @objc private func didUnlock() {
        DispatchQueue.main.async { [weak self] in
            self?.resumeFromUnlock()
        }
    }

    private func pauseForSleep() {
        machine.recordSleep()
        publishPhase()
        armTimer()
    }

    private func resumeFromWake() {
        machine.recordWake(at: Date(), unit: Self.jitterUnit())
        publishPhase()
        armTimer()
    }

    private func pauseForLock() {
        machine.recordScreenLock()
        publishPhase()
        armTimer()
    }

    private func resumeFromUnlock() {
        machine.recordScreenUnlock(at: Date(), unit: Self.jitterUnit())
        publishPhase()
        armTimer()
    }
}
