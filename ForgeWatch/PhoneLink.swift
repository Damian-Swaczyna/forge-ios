import Foundation
import Observation
import WatchConnectivity
import WatchKit
import ForgeCore

/// The running workout on the iPhone, as last heard, and sets finished on the wrist.
@MainActor @Observable
final class PhoneLink {
    private(set) var state = WatchState()
    /// The set that was just reported. Its button stays off until the iPhone answers with the next one.
    private(set) var reported: UUID?
    private var channel: Channel?

    func start() {
        guard channel == nil, WCSession.isSupported() else { return }
        let channel = Channel { [weak self] state in Task { @MainActor in self?.receive(state) } }
        self.channel = channel
        WCSession.default.delegate = channel
        WCSession.default.activate()
    }

    private func receive(_ new: WatchState) {
        state = new
        if new.next?.id != reported { reported = nil }
    }

    func finish(_ set: WatchState.NextSet, amount: Int) {
        guard reported != set.id else { return }
        reported = set.id
        WKInterfaceDevice.current().play(.success)
        let message = [WatchCoding.doneKey: WatchCoding.encode(WatchSetDone(setID: set.id, amount: amount))]
        let session = WCSession.default
        guard session.activationState == .activated else {
            reported = nil
            return
        }
        // Out of reach, the system delivers it later. A set reported twice is only ticked once.
        if session.isReachable {
            session.sendMessage(message, replyHandler: nil) { _ in WCSession.default.transferUserInfo([WatchCoding.doneKey: WatchCoding.encode(WatchSetDone(setID: set.id, amount: amount))]) }
        } else {
            session.transferUserInfo(message)
        }
        // Without an answer the button comes back. The iPhone ticks a set only once, so a repeated tap is harmless.
        Task {
            try? await Task.sleep(for: .seconds(8))
            if reported == set.id { reported = nil }
        }
    }

    #if DEBUG
    func preview(_ state: WatchState) { self.state = state }
    #endif
}

private final class Channel: NSObject, WCSessionDelegate, Sendable {
    let onState: @Sendable (WatchState) -> Void
    init(onState: @escaping @Sendable (WatchState) -> Void) { self.onState = onState }

    private func receive(_ values: [String: Any]) {
        if let state = WatchCoding.decode(WatchState.self, values[WatchCoding.stateKey]) { onState(state) }
    }
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) { receive(session.receivedApplicationContext) }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) { receive(applicationContext) }
}
