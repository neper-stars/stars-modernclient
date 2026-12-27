"""Text of a WinHelp file. usage: readhelp.py FILE.hlp > text

Format as documented by M. Winterhoff (helpfile.txt): internal file system, |SYSTEM, phrases (old or Hall), |TOPIC.
"""
import struct
import sys

data = open(sys.argv[1], "rb").read()
u16 = lambda b, o: struct.unpack_from("<H", b, o)[0]
i16 = lambda b, o: struct.unpack_from("<h", b, o)[0]
u32 = lambda b, o: struct.unpack_from("<I", b, o)[0]
i32 = lambda b, o: struct.unpack_from("<i", b, o)[0]

magic, directory = u32(data, 0), u32(data, 4)
assert magic == 0x00035F3F, hex(magic)


def internal(offset):
    used = u32(data, offset + 4)
    return data[offset + 9:offset + 9 + used]


def files():
    tree = internal(directory)
    page, root, levels = u16(tree, 4), u16(tree, 26), u16(tree, 32)
    pages = tree[38:]
    n = root
    for _ in range(levels - 1):
        n = u16(pages, n * page + 4)
    while n != 0xFFFF:
        p = pages[n * page:(n + 1) * page]
        count, following = u16(p, 2), u16(p, 6)
        o = 8
        for _ in range(count):
            end = p.index(0, o)
            yield p[o:end].decode("cp1252"), u32(p, end + 1)
            o = end + 5
        n = following


def lz77(b):
    out = bytearray()
    i = 0
    while i < len(b):
        flags = b[i]
        i += 1
        for bit in range(8):
            if i >= len(b):
                break
            if flags >> bit & 1:
                if i + 1 >= len(b):
                    i = len(b)
                    break
                w = b[i] | b[i + 1] << 8
                i += 2
                length, back = (w >> 12) + 3, (w & 0xFFF) + 1
                for _ in range(length):
                    out.append(out[-back] if back <= len(out) else 0)
            else:
                out.append(b[i])
                i += 1
    return bytes(out)


index = dict(files())
system = internal(index["|SYSTEM"])
minor, flags = u16(system, 2), u16(system, 10)
print(f"minor {minor} flags {flags} files {sorted(k for k in index if k.startswith('|'))}", file=sys.stderr)
compressed = minor > 16 and flags in (4, 8)
block = 2048 if minor <= 16 or flags == 8 else 4096

phrases = []
hall = "|PhrIndex" in index
if hall:
    p = internal(index["|PhrIndex"])
    count, size, packed = u32(p, 4), u32(p, 12), u32(p, 16)
    bits = u16(p, 24) & 0xF
    stream = p[28:]
    position = 0

    def bit():
        global position
        word = u32(stream, position // 32 * 4)
        value = word >> position % 32 & 1
        position += 1
        return value

    offsets = [0]
    for _ in range(count):
        n = 1
        while bit():
            n += 1 << bits
        for k in range(bits):
            n += bit() << k
        offsets.append(offsets[-1] + n)
    image = internal(index["|PhrImage"])
    if size != packed:
        image = lz77(image)
    phrases = [image[a:b] for a, b in zip(offsets, offsets[1:])]
elif "|Phrases" in index:
    p = internal(index["|Phrases"])
    count = u16(p, 0)
    if minor > 16:
        table, start = p[8:8 + 2 * (count + 1)], 8 + 2 * (count + 1)
        text = lz77(p[start:])
        base = 2 * (count + 1)
    else:
        table, text, base = p[4:4 + 2 * (count + 1)], p[4 + 2 * (count + 1):], 2 * (count + 1)
    offsets = [u16(table, 2 * k) - base for k in range(count + 1)]
    phrases = [text[a:b] for a, b in zip(offsets, offsets[1:])]


def unphrase(b, wanted):
    if not phrases or len(b) >= wanted:
        return b
    out = bytearray()
    i = 0
    while i < len(b):
        c = b[i]
        i += 1
        if hall:
            if c & 1 == 0:
                out += phrases[c >> 1]
            elif c & 3 == 1:
                out += phrases[128 + (c >> 2) * 256 + b[i]]
                i += 1
            elif c & 7 == 3:
                n = (c >> 3) + 1
                out += b[i:i + n]
                i += n
            elif c & 0xF == 7:
                out += b" " * ((c >> 4) + 1)
            else:
                out += b"\0" * ((c >> 4) + 1)
        elif 1 <= c <= 15:
            n = 256 * (c - 1) + b[i]
            i += 1
            out += phrases[n >> 1]
            if n & 1:
                out += b" "
        else:
            out.append(c)
    return bytes(out)


topic = internal(index["|TOPIC"])
pages = []
for o in range(0, len(topic), block):
    body = topic[o + 12:o + block]
    pages.append((lz77(body) if compressed else body)[:0x4000 - 12].ljust(0x4000 - 12, b"\0"))
old = minor <= 16
span = block if not compressed else 0x4000
first = i32(topic, 4)


def read(position, count):
    out = b""
    while count > 0:
        number, inside = divmod(position, 0x4000)
        if number >= len(pages) or inside < 12:
            break
        piece = pages[number][inside - 12:inside - 12 + count]
        if not piece:
            break
        out += piece
        count -= len(piece)
        position = (number + 1) * 0x4000 + 12
    return out


position = first
seen = set()
while position > 0 and position not in seen:
    seen.add(position)
    header = read(position, 21)
    if len(header) < 21:
        break
    size, wanted, _, following, one, kind = struct.unpack("<iiiiiB", header)
    body = read(position + 21, size - 21)
    second = unphrase(body[one - 21:], wanted)
    text = second.replace(b"\0", b"\n").decode("cp1252", "replace").strip()
    if kind == 2:
        print("\n=== " + text.split("\n")[0])
    elif text:
        print("\n".join(line for line in text.split("\n") if line.strip()))
    position = following
