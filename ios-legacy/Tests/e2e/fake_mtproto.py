# A tiny MTProto server for the host end-to-end test: obfuscated (padded) intermediate transport,
# auth key exchange with RSA_PAD, then MTProto 2.0; answers every RPC with rpc_error PHONE_NUMBER_INVALID.
import socket, struct, os, sys, hashlib, time, threading, zlib
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives import serialization

KEY = serialization.load_pem_private_key(open(sys.argv[2], 'rb').read(), None)
N = KEY.public_key().public_numbers().n; E = 65537; D = KEY.private_numbers().d
PRIME = int("c71caeb9c6b1c9048e6c522f70f13f73980d40238e3e21c14934d037563d930f48198a0aa7c14058229493d22530f4dbfa336f6e0ac925139543aed44cce7c3720fd51f69458705ac68cd4fe6b6b13abdc9746512969328454f18faf8c595f642477fe96bb2a941d5bcd1d4ac8cc49880708fa9b378e3c4f3a9060bee67cf9a4a4a695811051907e162753b56b0f6b410dba74d8a84b2a14b3144e0ef1284754fd17ed950d5965b4b9dd46582db1178d169c6bc465b0d6ff9ca3928fef5b9ae4e418fc15e83ebea0f87fa9ff5eed70050ded2849f47bf959d956850ce929851f0d8115f635b105ee2e4e15d04b2454bf6f4fadf034b10403119cd8e3b92fcc5b", 16)
KEYS = {}
log = lambda *a: print('[server]', *a, flush=True)

def sha1(b): return hashlib.sha1(b).digest()
def sha256(b): return hashlib.sha256(b).digest()
def tlbytes(b):
    if len(b) < 254: r = bytes([len(b)]) + b
    else: r = b'\xfe' + len(b).to_bytes(3, 'little') + b
    return r + b'\0' * (-len(r) % 4)
def read_tlbytes(d, o):
    l = d[o]; o += 1
    if l == 254: l = int.from_bytes(d[o:o+3], 'little'); o += 3
    v = d[o:o+l]; o += l
    while (o) % 4: o += 1
    return v, o
def ige(data, key, iv, enc):
    ecb = Cipher(algorithms.AES(key), modes.ECB())
    f = ecb.encryptor() if enc else ecb.decryptor()
    a, b = (iv[:16], iv[16:]) if enc else (iv[16:], iv[:16])
    # enc: x_prev=iv[16:], y_prev=iv[:16]
    yprev, xprev = iv[:16], iv[16:]
    out = b''
    for i in range(0, len(data), 16):
        blk = data[i:i+16]
        if enc:
            y = bytes(x ^ p for x, p in zip(f.update(bytes(u ^ v for u, v in zip(blk, yprev))), xprev))
            out += y; xprev, yprev = blk, y
        else:
            x = bytes(u ^ v for u, v in zip(f.update(bytes(u ^ v for u, v in zip(blk, xprev))), yprev))
            out += x; yprev, xprev = blk, x
    return out

class Conn:
    def __init__(self, s):
        self.s = s; self.buf = b''; self.auth_key = None; self.msg_seq = 0
    def recv_exact(self, n):
        while len(self.buf) < n:
            d = self.s.recv(65536)
            if not d: raise EOFError
            self.buf += self.dec.update(d) if hasattr(self, 'dec') else d
        r, self.buf = self.buf[:n], self.buf[n:]
        return r
    def handshake_transport(self):
        init = b''
        while len(init) < 64:
            d = self.s.recv(64 - len(init))
            if not d: raise EOFError
            init += d
        key, iv = init[8:40], init[40:56]
        rev = init[::-1]
        self.dec = Cipher(algorithms.AES(key), modes.CTR(iv)).decryptor()
        self.enc = Cipher(algorithms.AES(rev[8:40]), modes.CTR(rev[40:56])).encryptor()
        plain = self.dec.update(init)
        tag = plain[56:60]; dc = struct.unpack('<h', plain[60:62])[0]
        log('transport tag', tag.hex(), 'dc', dc)
        self.tag = tag; self.dc = dc
    def read_packet(self):
        if self.tag == b'\xef\xef\xef\xef':
            l = self.recv_exact(1)[0] & 0x7f
            if l == 0x7f: l = int.from_bytes(self.recv_exact(3), 'little')
            return self.recv_exact(l * 4)
        l = struct.unpack('<I', self.recv_exact(4))[0] & 0x7fffffff
        p = self.recv_exact(l)
        if self.tag == b'\xdd\xdd\xdd\xdd': p = p[:len(p) - (len(p) % 4)] if len(p) % 4 else p
        return p
    def send_packet(self, p):
        if self.tag == b'\xdd\xdd\xdd\xdd': p = p + os.urandom(0)
        if self.tag == b'\xef\xef\xef\xef':
            n = len(p) // 4
            h = bytes([n]) if n < 0x7f else b'\x7f' + n.to_bytes(3, 'little')
            self.s.sendall(self.enc.update(h + p)); return
        self.s.sendall(self.enc.update(struct.pack('<I', len(p)) + p))
    def msg_id(self):
        t = time.time(); self.msg_seq += 4
        return ((int(t) << 32) | (int((t % 1) * 2**30) << 2)) + self.msg_seq + 1
    def send_plain(self, body):
        self.send_packet(struct.pack('<qqi', 0, self.msg_id(), len(body)) + body)

    def run(self):
        self.handshake_transport()
        while True:
            p = self.read_packet()
            if len(p) == 4: log('transport error', struct.unpack('<i', p)); continue
            akid = struct.unpack('<q', p[:8])[0]
            if akid == 0: self.plain(p[20:])
            else: self.encrypted(p)

    def plain(self, b):
        cid = struct.unpack('<I', b[:4])[0]
        if cid in (0xbe7e8ef1, 0x60469778):
            self.nonce = b[4:20]; self.server_nonce = os.urandom(16)
            pq = 17 * 4294967311
            log('req_pq')
            self.send_plain(struct.pack('<I', 0x05162463) + self.nonce + self.server_nonce + tlbytes(pq.to_bytes(8, 'big')) +
                struct.pack('<IiQ', 0x1cb5c415, 1, self.fingerprint()))
        elif cid == 0xd712e4be:
            o = 36; p_, o = read_tlbytes(b, o); q_, o = read_tlbytes(b, o); fp = b[o:o+8]; o += 8
            enc, o = read_tlbytes(b, o)
            log('req_DH_params p', p_.hex(), 'q', q_.hex(), 'fp', fp.hex(), 'enc', len(enc))
            m = pow(int.from_bytes(enc, 'big'), D, N).to_bytes(256, 'big')
            temp_key = bytes(x ^ y for x, y in zip(m[:32], sha256(m[32:])))
            dwh = ige(m[32:], temp_key, b'\0' * 32, False)
            data = dwh[:192][::-1]
            if sha256(temp_key + data) != dwh[192:]: log('RSA_PAD hash mismatch'); return
            icid = struct.unpack('<I', data[:4])[0]
            o = 4; pq, o = read_tlbytes(data, o); _, o = read_tlbytes(data, o); _, o = read_tlbytes(data, o)
            self.new_nonce = data[o+32:o+64]
            log('inner %08x ok, new_nonce' % icid)
            self.a = int.from_bytes(os.urandom(256), 'big')
            ga = pow(3, self.a, PRIME)
            inner = struct.pack('<I', 0xb5890dba) + self.nonce + self.server_nonce + struct.pack('<i', 3) + tlbytes(PRIME.to_bytes(256, 'big')) + tlbytes(ga.to_bytes(256, 'big')) + struct.pack('<i', int(time.time()))
            awh = sha1(inner) + inner; awh += os.urandom(-len(awh) % 16)
            nn, sn = self.new_nonce, self.server_nonce
            self.tk = sha1(nn + sn) + sha1(sn + nn)[:12]
            self.tiv = sha1(sn + nn)[12:] + sha1(nn + nn) + nn[:4]
            self.send_plain(struct.pack('<I', 0xd0e8075c) + self.nonce + self.server_nonce + tlbytes(ige(awh, self.tk, self.tiv, True)))
        elif cid == 0xf5045f1f:
            enc, _ = read_tlbytes(b, 36)
            d = ige(enc, self.tk, self.tiv, False)
            inner = d[20:]
            o = 4 + 32 + 8; gb, o = read_tlbytes(inner, o)
            if sha1(inner[:o]) != d[:20]: log('client DH hash mismatch')
            ak = pow(int.from_bytes(gb, 'big'), self.a, PRIME).to_bytes(256, 'big')
            self.auth_key = ak; self.auth_key_id = sha1(ak)[-8:]
            h = sha1(self.new_nonce + b'\x01' + sha1(ak)[:8])[-16:]
            log('auth key ready', self.auth_key_id.hex())
            self.salt = bytes(x ^ y for x, y in zip(self.new_nonce[:8], self.server_nonce[:8]))
            KEYS[self.auth_key_id] = (ak, self.salt)
            self.send_plain(struct.pack('<I', 0x3bcbf734) + self.nonce + self.server_nonce + h)
        else:
            log('unknown plain %08x' % cid)

    def fingerprint(self):
        nb = N.to_bytes(256, 'big'); eb = (65537).to_bytes(3, 'big')
        return struct.unpack('<Q', sha1(tlbytes(nb) + tlbytes(eb))[-8:])[0]

    def kdf(self, msg_key, x):
        a = sha256(msg_key + self.auth_key[x:x+36]); b = sha256(self.auth_key[40+x:76+x] + msg_key)
        return a[:8] + b[8:24] + a[24:32], b[:8] + a[8:24] + b[24:32]

    def encrypted(self, p):
        if p[:8] not in KEYS: log('unknown auth key'); self.send_packet(struct.pack('<i', -404)); return
        self.auth_key, self.salt = KEYS[p[:8]]; self.auth_key_id = p[:8]
        msg_key = p[8:24]
        k, iv = self.kdf(msg_key, 0)
        pl = ige(p[24:], k, iv, False)
        if sha256(self.auth_key[88:120] + pl)[8:24] != msg_key: log('bad msg_key'); return
        self.session = pl[8:16]
        mid, seq, ln = struct.unpack('<qii', pl[16:32])
        self.handle(mid, pl[32:32+ln])

    def send_enc(self, body, reply=True):
        pl = self.salt + self.session + struct.pack('<qii', self.msg_id(), 1 if reply else 0, len(body)) + body
        pl += os.urandom(16 + (-(len(pl) + 16) % 16))
        mk = sha256(self.auth_key[96:128] + pl)[8:24]
        k, iv = self.kdf(mk, 8)
        self.send_packet(self.auth_key_id + mk + ige(pl, k, iv, True))

    def handle(self, mid, body):
        cid = struct.unpack('<I', body[:4])[0]
        if cid == 0x73f1f8dc:
            n = struct.unpack('<i', body[4:8])[0]; o = 8
            for _ in range(n):
                m, s_, l = struct.unpack('<qii', body[o:o+16]); self.handle(m, body[o+16:o+16+l]); o += 16 + l
            return
        if cid == 0x3072cfa1:
            d, _ = read_tlbytes(body, 4); return self.handle(mid, zlib.decompress(d))
        names = {0x62d6b459: 'msgs_ack', 0x7abe77ec: 'ping', 0xf3427b8c: 'ping_delay_disconnect', 0xb921bd04: 'get_future_salts', 0xda9b0d0d: 'invokeWithLayer', 0x58e4a740: 'rpc_drop_answer', 0xe7512126: 'destroy_session'}
        log('message %08x %s' % (cid, names.get(cid, '')))
        if cid == 0x62d6b459: return
        if cid in (0x7abe77ec, 0xf3427b8c):
            self.send_enc(struct.pack('<IqQ', 0x347773c5, mid, struct.unpack('<Q', body[4:12])[0])); return
        if cid == 0xda9b0d0d:
            inner = struct.unpack('<I', body[8:12])[0]
            log('  invokeWithLayer layer %d -> %08x' % (struct.unpack('<i', body[4:8])[0], inner))
        err = 'PHONE_MIGRATE_4' if (abs(self.dc) == 2 and os.environ.get('MIGRATE')) else 'PHONE_NUMBER_INVALID'
        log('  ->', err, 'on dc', self.dc)
        self.send_enc(struct.pack('<Iq', 0xf35c6d01, mid) + struct.pack('<Ii', 0x2144ca19, 400) + tlbytes(err.encode()))

srv = socket.socket(); srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('127.0.0.1', int(sys.argv[1]))); srv.listen(5)
log('listening')
while True:
    c, _ = srv.accept()
    log('connection')
    def go(c=c):
        try: Conn(c).run()
        except EOFError: log('closed')
        except Exception as e: import traceback; traceback.print_exc()
    threading.Thread(target=go, daemon=True).start()
