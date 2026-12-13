#!/usr/bin/env python3
"""Compute all 8192² F841 sector populations using the existing native reference.

Requires a local copy of FIRSTENC.EXE and the pinned JJFFE sources, Linux
x86-64, Python 3 and GNU binutils. Builds an ephemeral numeric harness, then
reports only aggregate statistics and hashes. The game executable is read as
data. Its application entry point is never invoked.
"""

import argparse
from collections import Counter
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def adapt(oracle, asm, tables):
    text, hashes = oracle.assembly(asm.decode(), tables)
    # Use the repository's existing four routines and stack convention.
    # Replace the pipe protocol with a row-major traversal and a byte per sector.
    head = text[:text.index('_start:\n')]
    tail = text[text.index('.section .data'):]
    if 'r14' in head:
        raise ValueError('Native reference now clobbers the loop register')
    body = '''_start:
 mov esp,OFFSET FLAT:stack_end
 xor r14d,r14d
next_sector:
 push 0
 mov eax,r14d
 shr eax,13
 shl eax,16
 push rax
 mov eax,r14d
 and eax,8191
 shl eax,16
 push rax
 push OFFSET FLAT:object
 push OFFSET FLAT:stars
 call FUNC_000841
 add rsp,40
 cmp eax,62
 ja failure
 mov BYTE PTR [all_counts+r14],al
 inc r14d
 cmp r14d,67108864
 jb next_sector
 xor r14d,r14d
emit:
 mov eax,1
 mov edi,1
 mov esi,OFFSET FLAT:all_counts
 add rsi,r14
 mov edx,67108864
 sub rdx,r14
 syscall
 test eax,eax
 jle failure
 add r14,rax
 cmp r14d,67108864
 jb emit
 xor edi,edi
 jmp exit_now
failure:
 mov edi,1
exit_now:
 mov eax,60
 syscall
'''
    return head + body + tail + '\nall_counts: .zero 67108864\n', hashes


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, default=Path.cwd())
    parser.add_argument('--exe', type=Path, required=True, help='FIRSTENC.EXE')
    parser.add_argument('--jjffe', type=Path, required=True, help='JJFFE directory containing ffe.asm and ffedat.asm')
    parser.add_argument('--counts', type=Path, help='Optional 8192x8192 byte array for direct comparison')
    args = parser.parse_args()
    sys.path.insert(0, str(args.repo.resolve() / 'tools'))
    import rebuild_source_galaxy_native as oracle

    exe = args.exe.read_bytes()
    asm = (args.jjffe / 'ffe.asm').read_bytes()
    dat = (args.jjffe / 'ffedat.asm').read_bytes()
    hashes = (oracle.sha(exe), oracle.sha(asm), oracle.sha(dat))
    if hashes != (oracle.EXE_SHA, oracle.ASM_SHA, oracle.DATA_SHA):
        parser.error('Inputs differ from the pinned native reference')
    code, procedure_hashes = adapt(oracle, asm, oracle.resource(dat.decode(), exe))
    with tempfile.TemporaryDirectory(prefix='elite-density-') as name:
        work = Path(name)
        (work/'test.s').write_text(code)
        subprocess.run(['as', '--64', '-o', 'test.o', 'test.s'], cwd=work, check=True)
        subprocess.run(['ld', '-o', 'test', 'test.o'], cwd=work, check=True)
        raw = subprocess.run([str(work/'test')], cwd=work, stdout=subprocess.PIPE,
                             timeout=300, check=True).stdout
    if len(raw) != 8192**2:
        raise ValueError('Native field is incomplete')
    histogram = Counter(raw)
    report = {
        'sectors': len(raw), 'entries': sum(k*v for k,v in histogram.items()),
        'empty': histogram[0], 'nonempty': len(raw)-histogram[0], 'maximum': max(histogram),
        'histogram': dict(sorted(histogram.items())), 'native_sha256': oracle.sha(raw),
        'index': 'dos_x + 8192 * dos_y',
        'exe_sha256': hashes[0], 'asm_sha256': hashes[1], 'ffedat_sha256': hashes[2],
        'native_procedure_hashes': procedure_hashes,
    }
    if args.counts:
        comparison = args.counts.read_bytes()
        report.update(generated_sha256=oracle.sha(comparison), identical=raw == comparison)
    print(json.dumps(report, indent=2))
    if not report.get('identical', True):
        raise SystemExit(1)


if __name__ == '__main__':
    main()
