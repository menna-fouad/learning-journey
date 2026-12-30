from mac_ref import MACReference
from random import seed, randint, random

DATA_W = 8
ACC_W = 32
NUM_RANDOM = 10000
SEED = 42

# a, b, en, clear

directed = [
    # Basic accumulation
    (3, 4, 1, 0),
    (2, 5, 1, 0),

    # Disabled accumulation
    (7, 8, 0, 0),

    # Clear and accumulate
    (3, 5, 1, 1),

    # Clear without accumulation
    (2, 2, 0, 1),

    # Signed arithmetic
    (-3, 4, 1, 0),
    (3, -4, 1, 0),
    (-3, -4, 1, 0),

    # Extreme operands
    (-128, -128, 1, 1),
    (-128, 127, 1, 1),
    (127, 127, 1, 1),

    # Zero operands
    (0, 127, 1, 0),
    (-128, 0, 1, 0),
]

min_val = -(1 << (DATA_W - 1))
max_val = (1 << (DATA_W - 1)) - 1

random_vectors = []

seed(SEED)
for _ in range(NUM_RANDOM):
    a = randint(min_val, max_val)
    b = randint(min_val, max_val)
    en = int(random() < 0.90)
    clear = int(random() < 0.02)

    random_vectors.append((a, b, en, clear))

mac = MACReference(data_w=DATA_W, acc_w=ACC_W)

vectors = directed + random_vectors

with open("vectors.txt", "w") as f:
    for a, b, en, clear in vectors:
        expected = mac.step(a, b, en, clear)
        f.write(f"{a} {b} {en} {clear} {expected}\n")

print(f"Generated {len(vectors)} test vectors.")
