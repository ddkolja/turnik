import os
import subprocess
import glob
import json

def get_text_from_image(image_path):
    # Use macOS Vision framework via a quick swift script
    swift_script = """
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
    """
    
    with open("temp_ocr.swift", "w") as f:
        f.write(swift_script)
        
    result = subprocess.run(["swift", "temp_ocr.swift", image_path], capture_output=True, text=True)
    return result.stdout.lower()

folder = "/Users/nikolai/.gemini/antigravity/brain/d0265fa9-cdaa-42cc-a73c-b6369eda093b/.tempmediaStorage/"
files = glob.glob(os.path.join(folder, "*.png"))

print(f"Scanning {len(files)} files...")

for file in files:
    try:
        text = get_text_from_image(file)
        if "разминка" in text or "warm" in text or "заминка" in text or "cool" in text or "routine" in text:
            print(f"\\n--- MATCH in {os.path.basename(file)} ---")
            # print first 500 chars to avoid huge logs
            print(text[:500].replace('\\n', ' | '))
    except Exception as e:
        pass
