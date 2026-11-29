import struct, sys, os, json

class CFB:
    def __init__(self, data):
        self.d = data
        assert data[:8] == bytes.fromhex('d0cf11e0a1b11ae1'), 'not CFB'
        self.ss = 1 << struct.unpack_from('<H', data, 30)[0]
        self.mss = 1 << struct.unpack_from('<H', data, 32)[0]
        self.nfat = struct.unpack_from('<I', data, 44)[0]
        self.dirstart = struct.unpack_from('<I', data, 48)[0]
        self.minicut = struct.unpack_from('<I', data, 56)[0]
        self.minifatstart = struct.unpack_from('<I', data, 60)[0]
        self.nminifat = struct.unpack_from('<I', data, 64)[0]
        self.difatstart = struct.unpack_from('<I', data, 68)[0]
        self.ndifat = struct.unpack_from('<I', data, 72)[0]
        self._load_fat()
        self._load_dir()
        self._load_minifat()

    def sec(self, i):
        off = (i + 1) * self.ss
        return self.d[off:off+self.ss]

    def _load_fat(self):
        header_difat = list(struct.unpack_from('<109I', self.d, 76))
        difat = [x for x in header_difat if x != 0xFFFFFFFF]
        cur = self.difatstart
        seen = set()
        while cur not in (0xFFFFFFFE, 0xFFFFFFFF) and cur not in seen and len(difat) < 1000000:
            seen.add(cur)
            s = self.sec(cur)
            vals = struct.unpack('<%dI' % (self.ss//4), s)
            difat.extend([x for x in vals[:-1] if x != 0xFFFFFFFF])
            cur = vals[-1]
        fat = []
        for fs in difat[:self.nfat]:
            s = self.sec(fs)
            fat.extend(struct.unpack('<%dI' % (self.ss//4), s))
        self.fat = fat

    def chain(self, start):
        out = []
        cur = start
        seen = set()
        while cur not in (0xFFFFFFFE, 0xFFFFFFFF) and cur not in seen:
            seen.add(cur)
            out.append(cur)
            if cur >= len(self.fat):
                break
            cur = self.fat[cur]
        return out

    def _load_dir(self):
        raw = b''.join(self.sec(i) for i in self.chain(self.dirstart))
        self.entries = []
        for off in range(0, len(raw), 128):
            e = raw[off:off+128]
            if len(e) < 128: break
            nlen = struct.unpack_from('<H', e, 64)[0]
            name = e[:max(0,nlen-2)].decode('utf-16le', 'replace') if nlen >= 2 else ''
            typ = e[66]
            start = struct.unpack_from('<I', e, 116)[0]
            size = struct.unpack_from('<Q', e, 120)[0]
            self.entries.append({'name': name, 'type': typ, 'start': start, 'size': size, 'index': len(self.entries)})
        root = self.entries[0]
        self.root = root
        self.mini_stream = b''.join(self.sec(i) for i in self.chain(root['start']))

    def _load_minifat(self):
        raw = b''.join(self.sec(i) for i in self.chain(self.minifatstart))
        self.minifat = list(struct.unpack('<%dI' % (len(raw)//4), raw))

    def read_mini(self, start, size):
        out = []
        cur = start
        seen = set()
        while cur not in (0xFFFFFFFE, 0xFFFFFFFF) and cur not in seen:
            seen.add(cur)
            off = cur * self.mss
            out.append(self.mini_stream[off:off+self.mss])
            if cur >= len(self.minifat): break
            cur = self.minifat[cur]
        return b''.join(out)[:size]

    def read(self, e):
        if e['size'] < self.minicut:
            return self.read_mini(e['start'], e['size'])
        return b''.join(self.sec(i) for i in self.chain(e['start']))[:e['size']]

    def tree(self, idx=0, prefix=''):
        out = []
        e = self.entries[idx]
        for i, x in enumerate(self.entries):
            if i == 0: continue
            out.append((i, x['type'], x['size'], x['name']))
        return out

if __name__ == '__main__':
    path = sys.argv[1]
    c = CFB(open(path,'rb').read())
    print('sectorsize', c.ss, 'nentries', len(c.entries))
    for i,e in enumerate(c.entries):
        print(i, e['type'], e['size'], repr(e['name']))
