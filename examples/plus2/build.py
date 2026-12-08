"""Insert the original provider bytes as the first nested component section."""
from pathlib import Path
import argparse
import subprocess

here = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('output', type=Path)
parser.add_argument('--provider', type=Path,
                    default=here / '../../checks/veriffi/artifacts/plus1/rocq-plus1.comp.wasm')
args = parser.parse_args()
provider = args.provider.read_bytes()
outer = subprocess.check_output(['wasm-tools', 'parse', here / 'linked.wat'])

def leb(n):
    return bytes([n]) if n < 128 else bytes([128 | (n % 128)]) + leb(n >> 7)

pos = 8
while pos < len(outer):
    section = outer[pos]
    start = pos
    pos += 1
    length = shift = 0
    while True:
        b = outer[pos]
        pos += 1
        length |= (b & 127) << shift
        if b < 128:
            break
        shift += 7
    if section == 4:
        args.output.write_bytes(outer[:start+1] + leb(len(provider)) + provider + outer[pos+length:])
        break
    pos += length
else:
    raise ValueError('missing provider section')
subprocess.run(['wasm-tools', 'validate', args.output], check=True)
