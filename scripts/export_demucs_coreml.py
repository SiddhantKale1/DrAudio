#!/usr/bin/env python3
"""Optional macOS helper script to convert MIT-licensed Demucs (htdemucs) to CoreML (.mlpackage)
for Dr Audio's on-device neural Stem Splitter.

Requirements (run on macOS with Python 3.10+):
    pip install torch torchaudio demucs coremltools

Output:
    assets/models/HTDemucs.mlpackage
"""

import os
import sys

def main():
    try:
        import torch
        import coremltools as ct
        from demucs.pretrained import get_model
    except ImportError as exc:
        print(f"Missing optional ML conversion dependencies: {exc}")
        print("Install with: pip install torch torchaudio demucs coremltools")
        sys.exit(1)

    print("Loading htdemucs pretrained weights...")
    model = get_model("htdemucs").models[0]
    model.eval()

    # Trace fixed 4-second stereo chunk at 44.1 kHz
    example_audio = torch.randn(1, 2, 44100 * 4)
    traced = torch.jit.trace(model, example_audio)

    mlmodel = ct.convert(
        traced,
        inputs=[ct.TensorType(name="audio", shape=example_audio.shape)],
        minimum_deployment_target=ct.target.iOS17,
    )

    out_dir = os.path.join(os.path.dirname(os.path.dirname(__file__)), "assets", "models")
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "HTDemucs.mlpackage")
    mlmodel.save(out_path)
    print(f"Saved CoreML stem splitter model to {out_path}")

if __name__ == "__main__":
    main()
