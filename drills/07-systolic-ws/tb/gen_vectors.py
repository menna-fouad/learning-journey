from gemm_ref import gemm_ref
import math
import numpy as np

def write_case(f, a, b, p, acc_w=32):
    M, K = a.shape
    N = b.shape[1]

    c = gemm_ref(a, b, acc_w)

    f.write(f"{M} {N} {K}\n")

    m_tiles = math.ceil(M / p)
    n_tiles = math.ceil(N / p)
    k_tiles = math.ceil(K / p)

    for m in range(m_tiles):
        for n in range(n_tiles):
            row_start = m * p
            col_start = n * p

            row_active = min(p, M - row_start)
            col_active = min(p, N - col_start)

            for k in range(k_tiles):
                k_start = k * p
                k_active = min(p, K - k_start)

                weight_sub = b[k_start : k_start + k_active,
                               col_start : col_start + col_active]

                weight_sub = np.pad(weight_sub, ((0, p - k_active),
                                                 (0, p - col_active)))

                for row in weight_sub:
                    f.write(" ".join(map(str, row)) + "\n")

                activation_sub = a[row_start : row_start + row_active,
                                   k_start : k_start + k_active]

                activation_sub = np.pad(activation_sub, ((0, 0),
                                                         (0, p - k_active)))

                for row in activation_sub:
                    f.write(" ".join(map(str, row)) + "\n")

            c_sub = c[row_start : row_start + row_active,
                      col_start : col_start + col_active]
            
            c_sub = np.pad(c_sub, ((0, p - row_active),
                                   (0, p - col_active)))

            for row in c_sub:
                f.write(" ".join(map(str, row)) + "\n")

def gen_vectors(p=2, acc_w=32, num_random=100, seed=42):
    rng = np.random.default_rng(seed)
    cases = []

    # Identity matrix
    a = rng.integers(-128, 128, size=(p, p), dtype=np.int8)
    b = np.eye(p, dtype=np.int8)
    cases.append((a, b))

    # Zero matrix
    a = rng.integers(-128, 128, size=(p, p), dtype=np.int8)
    b = np.zeros((p, p), dtype=np.int8)
    cases.append((a, b))

    # All ones
    a = np.ones((p, 8), dtype=np.int8)
    b = np.ones((8, p), dtype=np.int8)
    cases.append((a, b))

    # Mixed signed operands
    a = np.array([[1, -2], [-3, 4]], dtype=np.int8)
    b = np.array([[-5, 6], [7, -8]], dtype=np.int8)
    cases.append((a, b))

    # Extreme operand values
    a = np.array([[-128, 127], [127, -128]], dtype=np.int8)
    b = np.array([[127, -128], [-128, 127]], dtype=np.int8)
    cases.append((a, b))

    # K = 1
    a = rng.integers(-128, 128, size=(p, 1), dtype=np.int8)
    b = rng.integers(-128, 128, size=(1, p), dtype=np.int8)
    cases.append((a, b))

    # Partial single tile
    if p > 1:
        a = rng.integers(-128, 128, size=(p - 1, 5), dtype=np.int8)
        b = rng.integers(-128, 128, size=(5, p), dtype=np.int8)
        cases.append((a, b))

    # Partial multi-tile
    a = rng.integers(-128, 128, size=(p + 1, 5), dtype=np.int8)
    b = rng.integers(-128, 128, size=(5, p + 1), dtype=np.int8)
    cases.append((a, b))

    # Multiple full tiles
    a = rng.integers(-128, 128, size=(2*p, 5), dtype=np.int8)
    b = rng.integers(-128, 128, size=(5, 2*p), dtype=np.int8)
    cases.append((a, b))

    # Randomized test cases
    max_dim = 3*p

    for _ in range(num_random):
        M = rng.integers(1, max_dim + 1)
        N = rng.integers(1, max_dim + 1)
        K = rng.integers(1, 33)

        a = rng.integers(-128, 128, size=(M, K), dtype=np.int8)
        b = rng.integers(-128, 128, size=(K, N), dtype=np.int8)

        cases.append((a, b))

    # Write test vectors
    with open("vectors.txt", "w") as f:
        f.write(f"{len(cases)}\n")

        for a, b in cases:
            write_case(f, a, b, p, acc_w)

    print(f"Generated {len(cases)} test cases")

if __name__ == "__main__":
    gen_vectors()
