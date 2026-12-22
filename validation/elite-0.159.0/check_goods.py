"""Verify game tables directly against the supplied FIRSTENC.EXE."""
from pathlib import Path
import hashlib, struct, sys, re, json

def tables(exe):
    data = exe.read_bytes()
    assert hashlib.sha256(data).hexdigest() == "d919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72"
    offset = 0xc7a08
    for name,n in zip(('SUPPLY','POP_PRICE','RISK_PRICE','POP_STOCK','RISK_STOCK','MARKET'),(8,10,8,10,8,132)):
        values = list(struct.unpack_from('<%di' % n, data, offset))
        offset+=4*n
        yield name, values if n<132 else [values[i:i+4] for i in range(0,n,4)]

if __name__ == '__main__':
    source = (Path(__file__).resolve().parents[2]/'orbit-relay/scripts/dos_trade.gd').read_text()
    for name,expected in tables(Path(sys.argv[1])):
        actual = re.search('^const '+name+r' := (\[.*?\])$', source, re.S|re.M)[1]
        assert json.loads(actual)==expected, name
        print(name,len(expected))
