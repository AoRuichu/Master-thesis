import numpy as np
import struct

# -----------------------------------------------------------------------------
# Conversion helpers
# -----------------------------------------------------------------------------
def fp8_e4m3_to_float(value):
    """Convert FP8 E4M3 byte to Python float (approx IEEE 754-like)."""
    sgn = (value >> 7) & 0x1
    exp = (value >> 3) & 0xF
    man = value & 0x7
    bias = 7

    if exp == 0 and man == 0:
        return -0.0 if sgn else 0.0
    elif exp == 0:
        # subnormal
        return ((-1)**sgn) * (man / (2**3)) * (2**(-6))
    elif exp == 0xF:
        return float('inf') if man == 0 else float('nan')
    else:
        return ((-1)**sgn) * (1 + man / (2**3)) * (2**(exp - bias))

def bits_to_float32(bits):
    """Convert 32-bit int to Python float."""
    return struct.unpack('!f', struct.pack('!I', bits & 0xFFFFFFFF))[0]


# -----------------------------------------------------------------------------
# FP8 E4M3 structure
# -----------------------------------------------------------------------------
class FP8E4M3:
    def __init__(self, value):
        self.sgn = (value >> 7) & 0x1
        exp_raw = (value >> 3) & 0xF
        man_raw = value & 0x7
        if exp_raw != 0:
            self.man = (1 << 3) | man_raw
            self.exp = exp_raw - 7
            self.zero = False
        else:
            self.man = man_raw
            self.exp = -6
            self.zero = (man_raw == 0)

    def normalize(self):
        if self.man == 0:
            return
        bin_str = f"{self.man:04b}"
        shift_amt = len(bin_str) - len(bin_str.lstrip("0"))
        self.man = (self.man << shift_amt) & 0xF
        self.exp -= shift_amt


# -----------------------------------------------------------------------------
# FP8 E4M3 Dot4 with detailed numeric + binary debug
# -----------------------------------------------------------------------------
def fp8_e4m3_dot4_debug(in_X, in_W, in_scale_X, in_scale_W):
    assert len(in_X) == 4 and len(in_W) == 4

    print("\n====================== Stage 1: Decompose ======================")
    X = [FP8E4M3(x) for x in in_X]
    W = [FP8E4M3(w) for w in in_W]
    for i in range(4):
        X[i].normalize()
        W[i].normalize()
        valX = fp8_e4m3_to_float(in_X[i])
        valW = fp8_e4m3_to_float(in_W[i])
        print(f"X[{i}] raw=0x{in_X[i]:02X} => {valX: .6f}, sgn={X[i].sgn}, exp={X[i].exp}, man={X[i].man:04b}")
        print(f"W[{i}] raw=0x{in_W[i]:02X} => {valW: .6f}, sgn={W[i].sgn}, exp={W[i].exp}, man={W[i].man:04b}")

    # Stage 2
    scale_sum = in_scale_X + in_scale_W
    man_prod, exp_sum, sgn_prod = [], [], []
    print("\n====================== Stage 2: Multiply =======================")
    for i in range(4):
        mp = X[i].man * W[i].man
        es = X[i].exp + W[i].exp
        sp = X[i].sgn ^ W[i].sgn
        man_prod.append(mp)
        exp_sum.append(es)
        sgn_prod.append(sp)
        val = ((-1)**sp) * (X[i].man / (2**3)) * (W[i].man / (2**3)) * (2**es)
        print(f"[{i}] man_prod={mp:08b} ({mp}), exp_sum={es}, sgn_prod={sp}, → val={val: .6f}")

    # Stage 2.5
    man_prod_norm, exp_sum_norm = [], []
    print("\n============== Stage 2.5: Normalize Product ====================")
    for i in range(4):
        if X[i].zero or W[i].zero:
            man_prod_norm.append(0)
            exp_sum_norm.append(0)
        elif (man_prod[i] & 0x80):
            man_prod_norm.append(man_prod[i])
            exp_sum_norm.append(exp_sum[i] + 1)
        else:
            man_prod_norm.append(man_prod[i] << 1)
            exp_sum_norm.append(exp_sum[i])
        print(f"[{i}] man_prod_norm={man_prod_norm[i]:08b} ({man_prod_norm[i]}), exp_sum_norm={exp_sum_norm[i]}")

    # Stage 3
    exp_max = max(exp_sum_norm)
    scale_aligned = scale_sum + exp_max
    print("\n====================== Stage 3: Max Reduce ======================")
    print(f"exp_max={exp_max}, scale_sum={scale_sum}, scale_aligned={scale_aligned}")

    # Stage 4
    exp_diff = [exp_max - e for e in exp_sum_norm]
    print("\n================= Stage 4: Exponent Difference =================")
    for i in range(4):
        print(f"[{i}] exp_diff={exp_diff[i]}")

    # Stage 5
    man_align = []
    print("\n==================== Stage 5: Alignment ========================")
    for i in range(4):
        val = (man_prod_norm[i] << 5) >> exp_diff[i]
        if sgn_prod[i]:
            val = -val
        man_align.append(val)
        print(f"[{i}] man_align={val:016b} ({val}) -> scaled val={val / (2**12): .6f}")

    # Stage 6
    sum_ab = man_align[0] + man_align[1]
    sum_cd = man_align[2] + man_align[3]
    sum_all = sum_ab + sum_cd
    print("\n==================== Stage 6: Summation ========================")
    print(f"sum_ab={sum_ab:016b} ({sum_ab}), sum_cd={sum_cd:016b} ({sum_cd}), sum_all={sum_all:016b} ({sum_all})")
    print(f"→ sum_all (as float approx) = {sum_all / (2**12): .6f}")

    # Stage 7
    norm_sgn = 1 if sum_all < 0 else 0
    val_abs = abs(sum_all)
    def leading_zeros(v):
        b = f"{v:016b}"
        return len(b) - len(b.lstrip("0"))
    lzd = leading_zeros(val_abs)
    norm_man = (val_abs << lzd) & 0xFFFF
    norm_exp = 0 if lzd == 16 else (scale_aligned - lzd + 3)
    print("\n==================== Stage 7: Normalize ========================")
    print(f"norm_sgn={norm_sgn}, lzd={lzd}, norm_man={norm_man:016b} ({norm_man}), norm_exp={norm_exp}")
    print(f"→ normalized magnitude ≈ {(val_abs / (2**(15 - lzd))): .6f}")

    # Stage 8 (FP32 pack)
    exp_curr = 0 if norm_exp == 0 else norm_exp + 127
    sgn_curr = norm_sgn
    if norm_man == 0:
        man_curr = 0
    else:
        man_curr = int((norm_man / (1 << 15)) * (1 << 23)) & ((1 << 23) - 1)
    out_fp32 = (sgn_curr << 31) | (exp_curr << 23) | man_curr
    val_fp32 = bits_to_float32(out_fp32)
    print("\n==================== Stage 8: FP32 Pack ========================")
    print(f"sgn_curr={sgn_curr}, exp_curr={exp_curr:08b} ({exp_curr}), man_curr={man_curr:023b} ({man_curr})")
    print(f"out_fp32 = 0x{out_fp32:08X} → float32 = {val_fp32: .6f}")

    return out_fp32


# -----------------------------------------------------------------------------
# Example runs
# -----------------------------------------------------------------------------
if __name__ == "__main__":
    print("\nTest 1")
    X = [0x44, 0x44, 0x44, 0x44]
    W = [0x44, 0x44, 0x44, 0x44]
    out = fp8_e4m3_dot4_debug(X, W, 0x00, 0x00)
    print("Final FP32:", bits_to_float32(out))

    print("\nTest 2")
    X = [0xC4, 0x44, 0xC4, 0x44]
    W = [0xC4, 0xC4, 0x44, 0x44]
    out = fp8_e4m3_dot4_debug(X, W, 0x00, 0x00)
    print("Final FP32:", bits_to_float32(out))

    print("\nTest 3")
    X = [0xC6, 0x44, 0xC4, 0x44]
    W = [0xC4, 0xC4, 0x44, 0x44]
    out = fp8_e4m3_dot4_debug(X, W, 0x00, 0x00)
    print("Final FP32:", bits_to_float32(out))

    print(f"0x01 => {fp8_e4m3_to_float(0x01):.6f}")
    print("\nTest 4")
    X = [0x01, 0x01, 0x01, 0x01]
    W = [0x01, 0x01, 0x01, 0x01]
    out = fp8_e4m3_dot4_debug(X, W, 0x00, 0x00)
    print("Final FP32:", bits_to_float32(out))

    print(f"0x01 => {fp8_e4m3_to_float(0x01):.6f}")
    print("\nTest 4")
    X = [0x01, 0x01, 0x01, 0x01]
    W = [0x01, 0x01, 0x01, 0x01]
    out = fp8_e4m3_dot4_debug(X, W, 0x10, 0x03)
    print("Final FP32:", bits_to_float32(out))
