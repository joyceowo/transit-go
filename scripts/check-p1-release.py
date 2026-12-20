"""Check an uninstalled, Live-compiled Android APK. Never launch it."""
from pathlib import Path
import sys
import zipfile

def check(apk):
    with zipfile.ZipFile(apk) as archive:
        if any("assets/replay/" in name for name in archive.namelist()):
            raise ValueError("Replay assets in release APK")
        libs = [name for name in archive.namelist() if name.endswith("/libapp.so")]
        if not libs:
            raise ValueError("Missing AOT library")
        for lib in libs:
            data = archive.read(lib)
            for label in ["離線測試面板","套用至接力首頁","十五分鐘到站","無障礙低地板公車",
                          '"S20":', "接力公車", "轉乘示範 · 公車 → 捷運"]:
                if any(label.encode(codec) in data for codec in ["utf-8","utf-16-le"]):
                    raise ValueError(f"Debug content in {lib}: {label}")
        print("PASS no replay assets or debug sample markers in", libs)

if __name__ == "__main__":
    check(Path(sys.argv[1]))
