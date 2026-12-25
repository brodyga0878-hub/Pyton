"""Check the seven links in the published PDF against the actual game files."""
import hashlib
from pathlib import Path
import subprocess
import sys
import urllib.request

folder = Path(sys.argv[1])
pdf = folder / 'Elite-0.163.0-guide.pdf'
urls = [line.split()[-1] for line in subprocess.check_output(
    ['pdfinfo', '-url', str(pdf)], text=True).splitlines()[1:] if line.strip()]
prefix = ('https://raw.githubusercontent.com/brodyga0878-hub/Pyton/'
          'c1c8527dc5fa2330582916fbb606dcce1a165276/deliverables/elite-0.163.0/')
files = ['Elite-0.163.0-' + s for s in (
    'arm64.apk', 'Front.zip', 'Supply.zip', 'Raid.zip', 'Fleet.zip', 'Bank.zip', 'Hive.zip')]
if urls != [prefix + f for f in files]:
    raise ValueError('Incorrect PDF target or page order')
for url, name in zip(urls, files):
    expected = hashlib.sha256((folder / name).read_bytes()).digest()
    with urllib.request.urlopen(url, timeout=90) as response:
        if response.status != 200 or hashlib.sha256(response.read()).digest() != expected:
            raise ValueError('Incorrect download for ' + name)
    print('Verified', name, flush=True)
