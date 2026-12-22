#!/usr/bin/env python3
"""Plays the Telegram server for the SRP-2048 cloud password check (core.telegram.org/api/srp):
writes the parameters for Tests/SRPTests.m, runs it, and checks the client's M1 against the server's."""
import hashlib, os, subprocess, sys

# Telegram's 2048-bit safe prime, g = 3
P = int(
    "c71caeb9c6b1c9048e6c522f70f13f73980d40238e3e21c14934d037563d930f"
    "48198a0aa7c14058229493d22530f4dbfa336f6e0ac925139543aed44cce7c37"
    "20fd51f69458705ac68cd4fe6b6b13abdc9746512969328454f18faf8c595f64"
    "2477fe96bb2a941d5bcd1d4ac8cc49880708fa9b378e3c4f3a9060bee67cf9a4"
    "a4a695811051907e162753b56b0f6b410dba74d8a84b2a14b3144e0ef1284754"
    "fd17ed950d5965b4b9dd46582db1178d169c6bc465b0d6ff9ca3928fef5b9ae4"
    "e418fc15e83ebea0f87fa9ff5eed70050ded2849f47bf959d956850ce929851f"
    "0d8115f635b105ee2e4e15d04b2454bf6f4fadf034b10403119cd8e3b92fcc5b", 16)
G = 3

def H(*parts):
    h = hashlib.sha256()
    for p in parts:
        h.update(p)
    return h.digest()

def b256(n):
    return n.to_bytes(256, "big")

def main():
    binary, workdir = sys.argv[1], sys.argv[2]
    password = "пароль kx7 ✓".encode()
    salt1, salt2 = os.urandom(40), os.urandom(32)
    x_bytes = H(salt2, hashlib.pbkdf2_hmac("sha512", H(salt2, H(salt1, password, salt1), salt2), salt1, 100000), salt2)
    x = int.from_bytes(x_bytes, "big")
    v = pow(G, x, P)
    k = int.from_bytes(H(b256(P), b256(G)), "big")
    b = int.from_bytes(os.urandom(256), "big")
    B = (k * v + pow(G, b, P)) % P
    path = os.path.join(workdir, "srp_in.txt")
    with open(path, "w") as f:
        f.write("\n".join([salt1.hex(), salt2.hex(), str(G), b256(P).hex(), b256(B).hex(), password.hex()]) + "\n")
    out = subprocess.run([binary, path], capture_output=True, text=True, check=True).stdout.split()
    A_bytes, m1 = bytes.fromhex(out[0]), bytes.fromhex(out[1])
    A = int.from_bytes(A_bytes, "big")
    u = int.from_bytes(H(A_bytes, b256(B)), "big")
    S = pow(A * pow(v, u, P) % P, b, P)
    K = H(b256(S))
    hp, hg = H(b256(P)), H(b256(G))
    expected = H(bytes(x ^ y for x, y in zip(hp, hg)), H(salt1), H(salt2), A_bytes, b256(B), K)
    if m1 != expected:
        print("SRP test: FAILED (M1 differs)")
        sys.exit(1)
    print("SRP test: ok")

main()
