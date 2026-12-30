class MACReference():
    def __init__(self, data_w: int = 8, acc_w: int = 32):
        self.data_w = data_w
        self.acc_w = acc_w
        self.acc = 0

    def reset(self):
        self.acc = 0

    def wrap_signed(self, value: int, width: int) -> int:
        mask = (1 << width) - 1
        value &= mask

        if value & (1 << (width - 1)):
            value -= 1 << width

        return value

    def step(self, a, b, en, clear):
        if clear:
            self.acc = 0

        if en:
            self.acc += self.wrap_signed(a, self.data_w) * self.wrap_signed(b, self.data_w)
            self.acc = self.wrap_signed(self.acc, self.acc_w)

        return self.acc

mac = MACReference(data_w=8, acc_w=32)

mac.step(3, 4, en=1, clear=0)   # Returns 12
mac.step(2, 5, en=1, clear=0)   # Returns 22
mac.step(7, 8, en=0, clear=0)   # Returns 22
mac.step(3, 5, en=1, clear=1)   # Returns 15
mac.step(2, 2, en=0, clear=1)   # Returns 0

mac = MACReference(data_w=8, acc_w=32)

assert mac.step(3, 4, en=1, clear=0) == 12
assert mac.step(2, 5, en=1, clear=0) == 22
assert mac.step(7, 8, en=0, clear=0) == 22
assert mac.step(3, 5, en=1, clear=1) == 15
assert mac.step(2, 2, en=0, clear=1) == 0

# Signed arithmetic
assert mac.step(-128, -128, 1, 1) == 16384
assert mac.step(-128, 127, 1, 1) == -16256

# Reset
mac.reset()
assert mac.acc == 0

# Positive and negative overflow
mac = MACReference(data_w=8, acc_w=8)

assert mac.step(127, 1, 1, 1) == 127
assert mac.step(1, 1, 1, 0) == -128
assert mac.step(-1, 1, 1, 0) == 127

print("All reference model tests passed.")
