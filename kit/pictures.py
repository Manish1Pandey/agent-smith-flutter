"""Draws words as a picture file (PNG), so picture lessons need no photo and no extra package."""
import struct
import zlib

# Every letter is five columns of seven dots. The lowest bit of a column is the top dot.
SHAPES = {
    "0": "3E5149453E", "1": "00427F4000", "2": "4261514946", "3": "2141454B31", "4": "1814127F10", "5": "2745454539",
    "6": "3C4A494930", "7": "0171090503", "8": "3649494936", "9": "064949291E", "A": "7E1111117E", "B": "7F49494936",
    "C": "3E41414122", "D": "7F4141221C", "E": "7F49494941", "F": "7F09090901", "G": "3E4149497A", "H": "7F0808087F",
    "I": "00417F4100", "J": "2040413F01", "K": "7F08142241", "L": "7F40404040", "M": "7F020C027F", "N": "7F0408107F",
    "O": "3E4141413E", "P": "7F09090906", "Q": "3E4151215E", "R": "7F09192946", "S": "4649494931", "T": "01017F0101",
    "U": "3F4040403F", "V": "1F2040201F", "W": "3F4038403F", "X": "6314081463", "Y": "0708700807", "Z": "6151494543",
    " ": "0000000000", "-": "0808080808", ".": "0060600000",
}


def draw(*lines: str, dot: int = 8) -> bytes:
    """A white picture with these lines in black capitals. Returns the bytes of a PNG file."""
    lines = [line.upper() for line in lines]
    if unknown := {c for line in lines for c in line} - set(SHAPES):
        raise ValueError(f"draw knows only letters, digits, space, - and full stop. It cannot draw {sorted(unknown)}.")
    width = max(len(line) for line in lines) * 6 + 3
    rows = [[255] * width for _ in range(len(lines) * 10 + 3)]
    for i, line in enumerate(lines):
        for j, letter in enumerate(line):
            for x, column in enumerate(bytes.fromhex(SHAPES[letter])):
                for y in range(7):
                    if column >> y & 1:
                        rows[i * 10 + 3 + y][j * 6 + 2 + x] = 0
    # Each dot becomes a square of dot x dot pixels. A PNG row starts with a 0, which means: no filter.
    data = b"".join((b"\0" + b"".join(bytes([v]) * dot for v in row)) * dot for row in rows)

    def part(name: bytes, body: bytes) -> bytes:
        return struct.pack(">I", len(body)) + name + body + struct.pack(">I", zlib.crc32(name + body))

    size = struct.pack(">IIBBBBB", width * dot, len(rows) * dot, 8, 0, 0, 0, 0)  # 8 bits of grey for each pixel
    return b"\x89PNG\r\n\x1a\n" + part(b"IHDR", size) + part(b"IDAT", zlib.compress(data)) + part(b"IEND", b"")
