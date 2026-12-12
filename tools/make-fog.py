# /// script
# requires-python = ">=3.11,<3.14"
# dependencies = ["numpy", "pillow"]
# ///
import sys, numpy as np
from PIL import Image
rng = np.random.default_rng(7)
W, H = 1024, 384
f = np.fft.fft2(rng.standard_normal((H, W)))
fy, fx = np.meshgrid(np.fft.fftfreq(H), np.fft.fftfreq(W), indexing="ij")
r = np.sqrt((fx * 3.2) ** 2 + fy ** 2)                     # long sideways wisps
amp = np.where((r > 0.006) & (r < 0.045), 1 / np.maximum(r, 1e-4) ** 1.7, 0)
n = np.real(np.fft.ifft2(f * amp))                          # periodic in both axes => tiles seamlessly
lo, hi = np.percentile(n, [40, 99.8])
a = np.clip((n - lo) / (hi - lo), 0, 1) ** 1.4
a *= np.sin(np.linspace(0, np.pi, H))[:, None] ** 0.8        # fade top and bottom
Image.fromarray(np.dstack([np.full((H, W, 3), 255, np.uint8), (a * 255).astype(np.uint8)]), "RGBA").save(sys.argv[1])
