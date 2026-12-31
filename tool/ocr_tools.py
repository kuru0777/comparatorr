#!/usr/bin/env python3
"""Kuruluma giren OCR araçlarını hazırlar: Tesseract ve Poppler.

Sürümleri ve özetleri sabit arşivleri indirir, özeti tutmayanı reddeder ve
yalnızca gereken dosyaları build/ocr altına koyar. Hangi DLL'in gerektiği
elle listelenmez; .exe dosyasının içe aktarma tablosundan bulunur.

    python tool/ocr_tools.py            # indir ve hazırla
    python tool/ocr_tools.py --cache D  # D klasöründeki indirilmiş dosyaları kullan

7-Zip'in `7z` komutunu ister (GitHub'ın Windows makinesinde kuruludur).
"""
import argparse
import hashlib
import shutil
import struct
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "build" / "ocr"

TESSERACT = "5.5.3"
POPPLER = "26.09.0"
GITHUB = "https://github.com"
FILES = {
    "tesseract.exe": (
        f"{GITHUB}/tesseract-ocr/tesseract/releases/download/{TESSERACT}/tesseract-ocr-w64-setup-{TESSERACT}.20260724.exe",
        "bee9e3434bd94fd65387d9be28cd467a41f61b1275383b55b0f59a1331270ae4",
    ),
    "poppler.zip": (
        f"{GITHUB}/oschwartz10612/poppler-windows/releases/download/v{POPPLER}-0/Release-{POPPLER}-0.zip",
        "7a6f256a0ddf7536182246a5733331bf4677cbcc34f4663774947ad34556c8d0",
    ),
    "tur.traineddata": (
        f"{GITHUB}/tesseract-ocr/tessdata_fast/raw/4.1.0/tur.traineddata",
        "7393381111e1152420fc4092cb44eef4237580d21b92bf30d7d221aad192c6b7",
    ),
    "eng.traineddata": (
        f"{GITHUB}/tesseract-ocr/tessdata_fast/raw/4.1.0/eng.traineddata",
        "7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2",
    ),
}


def fetch(name: str, cache: Path) -> Path:
    url, digest = FILES[name]
    path = cache / name
    if not path.exists():
        print("indiriliyor:", url)
        with urllib.request.urlopen(url, timeout=120) as r, path.open("wb") as f:
            shutil.copyfileobj(r, f)
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != digest:
        path.unlink()
        sys.exit(f"{name}: beklenen özet {digest}, gelen {actual}")
    return path


def imports(path: Path) -> set[str]:
    """PE dosyasının içe aktardığı DLL adları, geç yüklenenler dahil."""
    b = path.read_bytes()
    pe = struct.unpack_from("<I", b, 0x3C)[0]
    count, opt_size = struct.unpack_from("<H", b, pe + 6)[0], struct.unpack_from("<H", b, pe + 20)[0]
    opt = pe + 24
    dirs = opt + (112 if struct.unpack_from("<H", b, opt)[0] == 0x20B else 96)
    sections = [struct.unpack_from("<IIII", b, opt + opt_size + 40 * i + 8) for i in range(count)]

    def at(rva: int) -> int:
        for vsize, vaddr, rsize, raw in sections:
            if vaddr <= rva < vaddr + max(vsize, rsize):
                return raw + rva - vaddr
        raise ValueError(f"{path.name}: {rva:#x} adresi bölüm dışında")

    names = set()
    # (dizin sırası, kayıt boyu, ad alanının yeri): içe aktarma ve geç yükleme tabloları.
    for index, size, name_at in ((1, 20, 12), (13, 32, 4)):
        rva = struct.unpack_from("<I", b, dirs + 8 * index)[0]
        if not rva:
            continue
        pos = at(rva)
        while name_rva := struct.unpack_from("<I", b, pos + name_at)[0]:
            start = at(name_rva)
            names.add(b[start : b.index(b"\0", start)].decode("ascii").lower())
            pos += size
    return names


def closure(exe: Path) -> list[Path]:
    """exe ve aynı klasörde duran, dolaylı da olsa istediği bütün DLL'ler."""
    # Evrensel C çalışma zamanı Windows 10 ve 11'in parçasıdır.
    local = {
        p.name.lower(): p
        for p in exe.parent.glob("*.dll")
        if p.name.lower() != "ucrtbase.dll" and not p.name.lower().startswith("api-ms-")
    }
    need, queue = [exe], [exe]
    while queue:
        for name in imports(queue.pop()):
            if name in local:
                p = local.pop(name)
                need.append(p)
                queue.append(p)
    return need


def main() -> None:
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--cache", type=Path, default=ROOT / "build" / "ocr-indirilen")
    cache = args.parse_args().cache.resolve()
    cache.mkdir(parents=True, exist_ok=True)
    files = {name: fetch(name, cache) for name in FILES}

    work = ROOT / "build" / "ocr-acilan"
    for d in (OUT, work):
        shutil.rmtree(d, ignore_errors=True)
    subprocess.run(["7z", "x", "-y", f"-o{work / 'tesseract'}", str(files["tesseract.exe"])], check=True, stdout=subprocess.DEVNULL)
    with zipfile.ZipFile(files["poppler.zip"]) as z:
        z.extractall(work / "poppler")

    # Uygulama araçları bu iki yerde arar: lib/app/settings.dart, _find.
    tess = OUT / "Tesseract-OCR"
    pop = OUT / "poppler" / "Library" / "bin"
    data = tess / "tessdata"
    data.mkdir(parents=True)
    pop.mkdir(parents=True)
    for p in closure(work / "tesseract" / "tesseract.exe"):
        shutil.copy2(p, tess)
    for p in closure(work / "poppler" / f"poppler-{POPPLER}" / "Library" / "bin" / "pdftoppm.exe"):
        shutil.copy2(p, pop)
    shutil.copytree(work / "tesseract" / "tessdata" / "configs", data / "configs")
    for lang in ("tur", "eng"):
        shutil.copy2(files[f"{lang}.traineddata"], data)
    for name in ("ucuncu_taraf_araclar.txt", "Tesseract-Apache-2.0.txt", "Poppler-GPL-3.txt"):
        shutil.copy2(ROOT / "installers" / "lisanslar" / name, OUT)

    for d in (tess, pop.parent.parent):
        size = sum(p.stat().st_size for p in d.rglob("*") if p.is_file())
        print(f"{d.name}: {sum(1 for p in d.rglob('*') if p.is_file())} dosya, {size / 1e6:.0f} MB")


if __name__ == "__main__":
    main()
