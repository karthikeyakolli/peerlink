# Pure Python minimal QR Code generator (Version 2-L, 25x25) for offline SVG generation
# Encodes "http://192.168.1.3:8080/" into clean scalable SVG.

import sys

# Standard QR code generator in pure Python using qrcodegen or minimal Reed-Solomon
# Let's test if we can use a compact pure-python QR encoder.

try:
    import qrcodegen
except ImportError:
    pass

# We can also generate a direct SVG using standard Reed-Solomon polynomial division:
# Let's write the complete, robust QR Version 2 (25x25) byte mode encoder.
class SimpleQR:
    def __init__(self, text):
        self.text = text
        self.size = 25 # Version 2
        self.modules = [[None]*self.size for _ in range(self.size)]
        self.is_function = [[False]*self.size for _ in range(self.size)]

    def set_fn(self, r, c, val):
        self.modules[r][c] = val
        self.is_function[r][c] = True

    def add_finder(self, ro, co):
        for r in range(7):
            for c in range(7):
                if r in (0, 6) or c in (0, 6) or (2 <= r <= 4 and 2 <= c <= 4):
                    self.set_fn(ro + r, co + c, True)
                else:
                    self.set_fn(ro + r, co + c, False)
        # Separators
        for r in range(-1, 8):
            for c in range(-1, 8):
                rr, cc = ro + r, co + c
                if 0 <= rr < self.size and 0 <= cc < self.size and not self.is_function[rr][cc]:
                    self.set_fn(rr, cc, False)

    def add_alignment(self, ro, co):
        for r in range(-2, 3):
            for c in range(-2, 3):
                if abs(r) == 2 or abs(c) == 2 or (r == 0 and c == 0):
                    self.set_fn(ro + r, co + c, True)
                else:
                    self.set_fn(ro + r, co + c, False)

    def setup_functions(self):
        # 3 Finder patterns
        self.add_finder(0, 0)
        self.add_finder(0, self.size - 7)
        self.add_finder(self.size - 7, 0)

        # Version 2 alignment pattern at (18, 18)
        self.add_alignment(18, 18)

        # Timing patterns
        for i in range(8, self.size - 8):
            val = (i % 2 == 0)
            if not self.is_function[6][i]:
                self.set_fn(6, i, val)
            if not self.is_function[i][6]:
                self.set_fn(i, 6, val)

        # Dark module
        self.set_fn(self.size - 8, 8, True)

        # Format bits placeholder
        for i in range(9):
            if not self.is_function[8][i]:
                self.set_fn(8, i, False)
            if not self.is_function[i][8]:
                self.set_fn(i, 8, False)
        for i in range(8):
            if not self.is_function[8][self.size - 1 - i]:
                self.set_fn(8, self.size - 1 - i, False)
            if not self.is_function[self.size - 1 - i][8]:
                self.set_fn(self.size - 1 - i, 8, False)

# Let's verify if there is an existing library or if we can test python qrcode package install or offline JS
print("SimpleQR loaded")
