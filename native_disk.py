"""Read CP/M files from an NCR F3 raw disk image."""

def extract(raw):
    # Inverse by sector, deliberately not the builder's logical-track loop.
    logical=bytearray(327680)
    for h in range(2):
        for c in range(40):
            for s in range(8):
                src=((c*2+h)*8+s)*512;dst=((h*40+c)*8+s)*512
                logical[dst:dst+512]=raw[src:src+512]
    files={}
    for at in range(12288,16384,32):
        row=logical[at:at+32]
        if row[0]==0xE5:continue
        name=row[1:9].decode().strip()+'.'+row[9:12].decode().strip()
        extent=row[12]+32*row[14];size=((extent&1)*128+row[15])*128
        content=b''.join(logical[12288+b*2048:12288+(b+1)*2048] for b in row[16:32] if b)
        files.setdefault(name,[]).append((extent&~1,bytes(content[:size])))
    return {k:b''.join(x[1] for x in sorted(parts)) for k,parts in files.items()}
