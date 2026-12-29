import AVFoundation

func expect(_ condition: Bool, _ message: String) throws {
    if !condition { throw VoiceError(message) }
}

@main
enum Tests {
    static func main() async {
        do {
            try checkInterface()
            try checkEvents()
            let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            let recognizer = try Recognizer(modelsDirectory: directory)
            try checkLifecycle(recognizer)
            for (language, keywords) in [
                ("ru", ["привет", "дела", "проверка"]),
                ("en", ["hello", "today", "test"]),
            ] {
                let url = URL(fileURLWithPath: ".build/fixtures/\(language).aiff")
                let samples = try await decode(url)
                try checkSpeech(recognizer, samples, language, keywords)
                if language == "ru" {
                    for rate in [44_100, 48_000] {
                        var stereo = SpeechAudio.settings
                        stereo[AVSampleRateKey] = rate
                        stereo[AVNumberOfChannelsKey] = 2
                        if rate == 48_000 {
                            stereo[AVLinearPCMBitDepthKey] = 16
                            stereo[AVLinearPCMIsFloatKey] = false
                        }
                        let converted = try await decode(url, settings: stereo)
                        try expect(abs(converted.count - samples.count) <= 64, "Длина меняется при ресемплинге.")
                        print("Стерео · \(rate) Гц → 16 000 Гц")
                        try checkSpeech(recognizer, converted, language, keywords)
                    }
                    try checkPauses(recognizer, samples)
                }
            }
            print("Все проверки пройдены.")
        } catch {
            let description = String(describing: error as NSError)
            FileHandle.standardError.write(Data(("Ошибка. " + description + "\n").utf8))
            exit(1)
        }
    }

    static func checkEvents() throws {
        var transcript = Transcript()
        try transcript.apply(Data(#"[{"type":"partial","open":[{"text":"Привет"}],"tail":[{"text":"мир"}]}]"#.utf8))
        try expect(transcript.text == "Привет мир", "Черновой текст потерян.")
        try transcript.apply(Data(#"[{"type":"commit","words":[{"text":"Привет,"}]},{"type":"partial","open":[],"tail":[{"text":"Маша!"}]}]"#.utf8))
        try expect(transcript.text == "Привет, Маша!", "Повтор при уточнении слов.")
        try transcript.apply(Data(#"[{"type":"eou"},{"type":"commit","words":[{"text":"Маша!"}]}]"#.utf8))
        try expect(transcript.committed == transcript.text, "Остался незавершённый текст.")
        let replacement = #"[{"type":"replace","words":[{"text":"Раз"},{"text":"!","join":true},{"text":"\n\n","join":true},{"text":"Два."}]}]"#
        try transcript.apply(Data(replacement.utf8))
        try expect(transcript.text == "Раз!\n\nДва.", "Пробелы или абзацы расставлены неверно.")
    }

    static func checkLifecycle(_ recognizer: Recognizer) throws {
        do {
            try recognizer.start(language: "bad-language")
            throw VoiceError("Принят неизвестный язык.")
        } catch let error as VoiceError where error.reason.hasPrefix(L("Could not start recognition. ")) {}
        try recognizer.start(language: "ru")
        _ = try recognizer.push(Array(repeating: 0, count: 8_000))
        recognizer.cancel()
        recognizer.cancel()
        try recognizer.start(language: "ru")
        _ = try recognizer.push(Array(repeating: 0, count: 48_000))
        try expect(try recognizer.finish().isEmpty, "Обнаружена речь в тишине.")
        try expect(SpeechAudio.level([0, 0, 0]) == 0, "Индикатор тишины не на нуле.")
    }

    static func decode(_ url: URL, settings: [String: Any] = SpeechAudio.settings) async throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw VoiceError("Нет дорожки в \(url.lastPathComponent).")
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? VoiceError("Ошибка чтения аудио.") }
        let converter = SpeechAudio()
        var audio: [Float] = []
        while let buffer = output.copyNextSampleBuffer() {
            audio += try converter.samples(from: buffer)
        }
        audio += try converter.finish()
        if let error = reader.error { throw error }
        try expect(audio.count > 16_000 && SpeechAudio.level(audio) > 0, "Пустой пример голоса.")
        return audio
    }

    static func checkSpeech(
        _ recognizer: Recognizer, _ samples: [Float], _ language: String, _ keywords: [String]
    ) throws {
        let start = Date()
        try recognizer.start(language: language)
        var updates = 0
        let block = 512
        for i in stride(from: 0, to: samples.count, by: block) {
            if let text = try recognizer.push(Array(samples[i..<min(i + block, samples.count)])),
                !text.isEmpty
            {
                updates += 1
            }
        }
        let text = try recognizer.finish()
        let milliseconds = Int(-start.timeIntervalSinceNow * 1000)
        print("\(language) · \(updates) обновлений · \(milliseconds) мс · \(text)")
        try expect(updates > 0, "Нет промежуточного результата.")
        for word in keywords {
            try expect(text.lowercased().contains(word), "В ответе нет «\(word)».")
        }
    }

    static func checkPauses(_ recognizer: Recognizer, _ samples: [Float]) throws {
        let count = 8
        let silence = [Float](repeating: 0, count: 21_120)
        try recognizer.start(language: "ru")
        for _ in 0..<count {
            _ = try recognizer.push(samples)
            _ = try recognizer.push(silence)
        }
        let text = try recognizer.finish()
        let matches = text.lowercased().components(separatedBy: "проверка").count - 1
        try expect(matches == count, "Потеря или дубль после паузы. Получено \(matches) из \(count). Текст теста — \(text)")
        try expect(text.count > 300, "Длинная фраза была обрезана.")
        print("Паузы · \(matches) фраз · \(text.count) символов")
    }
}
