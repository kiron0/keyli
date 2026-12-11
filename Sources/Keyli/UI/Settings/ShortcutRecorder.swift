import SwiftUI
import AppKit

final class ShortcutRecorder: ObservableObject {
    @Published var recordingId: String?
    private var monitor: Any?

    func start(onKeys: @escaping (String, [String]) -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let id = self.recordingId else { return event }
            if event.keyCode == 53 {
                DispatchQueue.main.async { self.recordingId = nil }
                return nil
            }
            let keys = ShortcutManager.keys(keyCode: event.keyCode, flags: event.modifierFlags)
            guard !keys.isEmpty else { return nil }
            DispatchQueue.main.async {
                onKeys(id, keys)
                self.recordingId = nil
            }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recordingId = nil
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
