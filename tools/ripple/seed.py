"""Initialize an installed Ripple once, while its development engine is stopped."""
from pathlib import Path
import filecmp
import os
import shutil
import subprocess
import sys
import tempfile

def seed(source, destination):
    if destination.is_symlink() or destination.resolve() != destination:
        raise ValueError(f"拒绝链接目录 {destination}")
    if destination.exists():
        if not destination.is_dir() or not any(destination.iterdir()):
            raise ValueError(f"目标已存在但不是有效的数据目录，请检查 {destination}")
        return
    if source.resolve() != source or not source.is_dir():
        raise ValueError(f"无效来源 {source}")
    files = []
    for item in source.rglob("*"):
        if item.is_symlink() or not (item.is_dir() or (item.is_file() and item.stat().st_nlink == 1)):
            raise ValueError(f"拒绝链接或特殊文件 {item}")
        if item.is_file():
            files.append(item.relative_to(source))
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        copy = Path(tmp) / "data"
        shutil.copytree(source, copy)
        copy.chmod(0o700)
        for name in files:
            if not filecmp.cmp(source / name, copy / name, shallow=False):
                raise ValueError(f"复制校验失败 {name}")
        # Never replace another process's newly initialized directory.
        import ctypes
        libc = ctypes.CDLL(None, use_errno=True)
        if libc.renamex_np(os.fsencode(copy), os.fsencode(destination), 4) != 0:  # RENAME_EXCL
            raise OSError(ctypes.get_errno(), "无法创建独立数据目录")
        print(f"已复制并校验 {len(files)} 个文件 → {destination}")

if __name__ == "__main__":
    os.umask(0o077)
    dev = Path(__file__).resolve().parents[2] / "build/ripple"
    library = Path.home() / "Library"
    target = library / "Ripple"
    if not target.exists():
        for name in ("RippleIME", "RippleSettings"):
            if subprocess.run(["pgrep", "-u", str(os.getuid()), "-x", name], stdout=subprocess.DEVNULL).returncode != 1:
                sys.exit("请先退出 Ripple 和 Ripple 设置")
        backups = dev / "Support/Backups"
        if backups.is_dir() and any(backups.iterdir()):
            seed(backups, library / "Application Support/Ripple/Backups")
    seed(dev / "Rime", target)
