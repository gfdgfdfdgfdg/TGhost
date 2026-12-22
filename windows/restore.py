"""Reproduce the Windows source checkout without changing an existing tree."""
from pathlib import Path
import subprocess as sp
import sys

ROOT = Path(__file__).resolve().parent
REV = '00e0d90e6e80591aa371cc667f3fe1f580e6374e'
SOURCE = 'https://github.com/telegramdesktop/tdesktop.git'
PATCH = ROOT / 'EyeGram-Windows.patch'


def git(*args):
    sp.run(['git', '-c', 'http.sslBackend=openssl',
            '-c', 'core.longpaths=true', *args], check=True)


def main():
    dst = ROOT / 'tdesktop'
    if dst.exists():
        print('Existing checkout kept at', dst)
        return
    if not PATCH.is_file():
        sys.exit('Missing EyeGram-Windows.patch')
    git('init', str(dst))
    git('-C', str(dst), 'remote', 'add', 'origin', SOURCE)
    git('-C', str(dst), 'fetch', '--depth=1', 'origin', REV)
    git('-C', str(dst), 'switch', '-c', 'eyegram/windows', REV)
    git('-C', str(dst), 'apply', '--check', '--binary', str(PATCH))
    git('-C', str(dst), 'apply', '--binary', str(PATCH))
    git('-C', str(dst), 'submodule', 'update', '--init',
        '--recursive', '--depth=1', '--jobs=4')


if __name__ == '__main__':
    main()
