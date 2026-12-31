"""Fetch only missing local CPU models, verify every artifact."""

import hashlib
from pathlib import Path
from shutil import copyfileobj
from urllib.request import urlopen

from rag.index import MODELS

mini = "Xenova/all-MiniLM-L6-v2/resolve/main/"
files = {
    "model.onnx": (
        mini + "onnx/model_quantized.onnx",
        "afdb6f1a0e45b715d0bb9b11772f032c399babd23bfc31fed1c170afc848bdb1",
    ),
    "tokenizer.json": (
        mini + "tokenizer.json",
        "da0e79933b9ed51798a3ae27893d3c5fa4a201126cef75586296df9b4d2c62a0",
    ),
    "qwen.gguf": (
        "Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf",
        "74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db",
    ),
}


def verify(path: Path, expected):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest() == expected


if __name__ == "__main__":
    MODELS.mkdir(exist_ok=True, parents=True)
    for name, (url, checksum) in files.items():
        path = MODELS / name
        if not path.exists():
            temp = path.with_suffix(".download")
            with (
                urlopen(
                    "https://huggingface.co/" + url + "?download=true", timeout=300
                ) as response,
                temp.open("wb") as out,
            ):
                copyfileobj(response, out)
            if not verify(temp, checksum):
                raise ValueError(name)
            temp.replace(path)
        if not verify(path, checksum):
            raise ValueError(name)
        print("Verified", name)
