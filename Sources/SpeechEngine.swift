import AVFoundation

/// All recognizer calls and delegate callbacks are serialized. Blocking device
/// start/stop calls must not hold that queue, or the main thread.
final class SpeechEngine: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    enum Event {
        case listening
        case update(level: Double, text: String?)
        case finished(String)
        case failed(String)
    }

    typealias Listener = (Event) -> Void

    private let queue = DispatchQueue(label: "VoxletAir.speech", qos: .userInitiated)
    private let hardware = DispatchQueue(label: "VoxletAir.device", qos: .userInitiated)
    private var recognizer: Recognizer?
    private var recording: Recording?

    private final class Recording {
        let session = AVCaptureSession()
        let output = AVCaptureAudioDataOutput()
        let audio = SpeechAudio()
        let listener: Listener
        var receivedAudio = false
        var lastBuffer = ProcessInfo.processInfo.systemUptime
        var nextMeterUpdate = 0.0
        var observers: [NSObjectProtocol] = []

        init(listener: @escaping Listener) throws {
            self.listener = listener
            guard let device = AVCaptureDevice.default(for: .audio) else {
                throw VoiceError(L("Choose a microphone in macOS Sound settings."))
            }
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                throw VoiceError(L("Could not connect to the microphone."))
            }
            session.addInput(input)
            output.audioSettings = SpeechAudio.settings
            guard session.canAddOutput(output) else {
                throw VoiceError(L("Could not configure the audio stream."))
            }
            session.addOutput(output)
        }

        func send(_ event: Event) {
            DispatchQueue.main.async { [listener] in listener(event) }
        }

        deinit {
            for observer in observers { NotificationCenter.default.removeObserver(observer) }
        }
    }

    private func readyModel() throws -> Recognizer {
        if let recognizer { return recognizer }
        guard let directory = Bundle.main.resourceURL?.appendingPathComponent("Models") else {
            throw VoiceError(L("Missing Models folder. Reinstall Voxlet Air."))
        }
        let model = try Recognizer(modelsDirectory: directory)
        recognizer = model
        return model
    }

    func prepare() {
        // A failed preload is retried and reported on the first actual request.
        queue.async { _ = try? self.readyModel() }
    }

    func start(language: String, listener: @escaping Listener) {
        queue.async {
            guard self.recording == nil else { return }
            do {
                let model = try self.readyModel()
                let capture = try Recording(listener: listener)
                try model.start(language: language)
                self.recording = capture
                capture.output.setSampleBufferDelegate(self, queue: self.queue)
                self.observe(capture)
                self.hardware.async {
                    capture.session.startRunning()
                    if !capture.session.isRunning {
                        self.queue.async {
                            self.fail(capture, L("Could not start the microphone."))
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async { listener(.failed(error.localizedDescription)) }
            }
        }
    }

    private func observe(_ capture: Recording) {
        for name in [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification] {
            let token = NotificationCenter.default.addObserver(
                forName: name, object: capture.session, queue: nil
            ) { [weak self, weak capture] _ in
                guard let self, let capture else { return }
                self.queue.async { self.fail(capture, L("Recording was interrupted. Check your microphone.")) }
            }
            capture.observers.append(token)
        }
        checkSignal(capture)
    }

    private func checkSignal(_ capture: Recording) {
        queue.asyncAfter(deadline: .now() + 3) { [weak self, weak capture] in
            guard let self, let capture, self.recording === capture else { return }
            let timeout = capture.receivedAudio ? 3.0 : 7.0
            if ProcessInfo.processInfo.systemUptime - capture.lastBuffer >= timeout {
                self.fail(capture, L("No microphone signal. Check your input device."))
            } else {
                self.checkSignal(capture)
            }
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let capture = recording, output === capture.output, let recognizer else { return }
        do {
            let samples = try capture.audio.samples(from: sampleBuffer)
            guard !samples.isEmpty else { return }
            let now = ProcessInfo.processInfo.systemUptime
            capture.lastBuffer = now
            if !capture.receivedAudio {
                capture.receivedAudio = true
                capture.send(.listening)
            }
            let updated = try recognizer.push(samples)
            if updated != nil || now >= capture.nextMeterUpdate {
                capture.nextMeterUpdate = now + 0.04
                capture.send(.update(level: SpeechAudio.level(samples), text: updated))
            }
        } catch {
            fail(capture, error.localizedDescription)
        }
    }

    func stop(discard: Bool = false) {
        queue.async {
            guard let capture = self.recording, let recognizer = self.recognizer else { return }
            self.disconnect(capture)
            if discard {
                recognizer.cancel()
                return
            }
            do {
                let remaining = try capture.audio.finish()
                if !remaining.isEmpty { _ = try recognizer.push(remaining) }
                capture.send(.finished(try recognizer.finish()))
            } catch {
                recognizer.cancel()
                capture.send(.failed(error.localizedDescription))
            }
        }
    }

    private func fail(_ capture: Recording, _ message: String) {
        guard recording === capture else { return }
        disconnect(capture)
        recognizer?.cancel()
        capture.send(.failed(message))
    }

    private func disconnect(_ capture: Recording) {
        recording = nil
        hardware.async {
            capture.session.stopRunning()
            capture.output.setSampleBufferDelegate(nil, queue: nil)
        }
    }
}
