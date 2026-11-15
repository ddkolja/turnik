
    import Cocoa
    import Vision

    let args = ProcessInfo.processInfo.arguments
    if args.count < 2 { exit(1) }
    let imagePath = args[1]
    let url = URL(fileURLWithPath: imagePath)

    guard let cgImage = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        exit(1)
    }

    let request = VNRecognizeTextRequest { request, error in
        guard let observations = request.results as? [VNRecognizedTextObservation], error == nil else {
            return
        }
        for observation in observations {
            if let topCandidate = observation.topCandidates(1).first {
                print(topCandidate.string)
            }
        }
    }
    request.recognitionLanguages = ["ru-RU", "en-US"]
    
    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    try? handler.perform([request])
    