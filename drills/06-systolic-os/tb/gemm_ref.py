import numpy as np

def wrap_signed(value: int, width: int) -> int:
    mask = (1 << width) - 1
    value &= mask

    if value & (1 << (width - 1)):
        value -= 1 << width

    return value

def gemm_ref(a, b, acc_w=32):
    if a.ndim != 2 or b.ndim != 2:
        raise ValueError("Arrays are not 2D")
    elif a.shape[1] != b.shape[0]:
        raise ValueError("Inner dimensions don't match")
    else:
        a_int64 = a.astype(np.int64)
        b_int64 = b.astype(np.int64)

        vec_func = np.vectorize(wrap_signed)
        return vec_func(a_int64 @ b_int64, acc_w)
