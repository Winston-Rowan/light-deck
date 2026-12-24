"""MCHOSE Mix 87-III keyboard lighting controller (reverse-engineered HID protocol).

Frame layout (64 bytes, sent to HID with a leading 0x00 report ID byte):
  [0]=0x55  [1]=cmd  [2]=0x00  [3]=sum(frame[4:64]) & 0xFF  [4]=0x38 ...
Commands:
  0x03 query device info, 0x04 query?, 0x05 query state/config, 0x06 set lighting,
  0xf1/0xf2 config/token
Lighting payload S (24 bytes) starts at offset 16 (A frame) / 8 (B frame):
  S[0]=effect id, S[1]=brightness(0-100), S[2]=speed, S[4]=effect flag,
  S[6:9]=RGB, rest fixed.
"""
import hid
import time

VID, PID = 0x3837, 0x300D

# Default template for the 24-byte lighting settings payload
def build_payload(effect, r, g, b, brightness=100, speed=2, flag=None):
    if flag is None:
        flag = 1 if effect in (1, 4, 5, 6, 7, 8, 9) else 0
    s = bytearray(24)
    s[0] = effect & 0xFF
    s[1] = brightness & 0xFF
    s[2] = speed & 0xFF
    s[3] = 0
    s[4] = flag & 0xFF
    s[5] = 0
    s[6], s[7], s[8] = r & 0xFF, g & 0xFF, b & 0xFF
    s[12:] = bytes.fromhex('05 00 00 00 03 32 02 01 01 ff 00 00')
    return bytes(s)


def _seal(frame):
    f = bytearray(frame)
    f[3] = sum(f[4:64]) & 0xFF
    return bytes(f)


def frame_set_a(s):
    f = bytearray(64)
    f[0], f[1], f[2], f[4] = 0x55, 0x06, 0x00, 0x38
    f[5:16] = bytes.fromhex('00 00 00 50 00 aa bb 04 01 00 04')
    f[16:16+len(s)] = s
    for i in range(16+len(s), 64):
        f[i] = 0x10
    return _seal(f)


def frame_set_b(s):
    f = bytearray(64)
    f[0], f[1], f[2], f[4] = 0x55, 0x06, 0x00, 0x38
    f[5:8] = bytes.fromhex('08 00 00')
    f[8:8+len(s)] = s
    for i in range(8+len(s), 64):
        f[i] = 0x10
    return _seal(f)


def frame_simple(cmd, body4=0x38):
    """Build a simple query frame: 55 <cmd> 00 <chk> 38 00 ..."""
    f = bytearray(64)
    f[0], f[1], f[2], f[4] = 0x55, cmd, 0x00, body4
    return _seal(f)


def find_keyboard():
    for d in hid.enumerate(VID, PID):
        if d.get('interface_number') == 1:
            return d['path']
    return None


class Keyboard:
    def __init__(self):
        p = find_keyboard()
        if not p:
            raise RuntimeError('Mix 87 keyboard (MI_01) not found')
        self.dev = hid.device()
        self.dev.open_path(p)
        self.dev.set_nonblocking(1)

    def close(self):
        try:
            self.dev.close()
        except Exception:
            pass

    def send(self, frame64, wait=0.05):
        assert len(frame64) == 64
        self.dev.write(b'\x00' + frame64)
        time.sleep(wait)
        out = b''
        while True:
            r = self.dev.read(65, timeout_ms=25)
            if not r:
                break
            out += bytes(r)
        return out

    def query_state(self):
        resp = self.send(frame_simple(0x05), 0.15)
        # response: aa 05 00 chk 38 ... settings blob at offset 16
        if len(resp) >= 40 and resp[0] == 0xAA and resp[1] == 0x05:
            s = resp[16:40]
            return {'effect': s[0], 'brightness': s[1], 'speed': s[2],
                    'r': s[6], 'g': s[7], 'b': s[8], 'raw': resp}
        return {'raw': resp}

    def set_lighting(self, effect, r, g, b, brightness=100, speed=2):
        s = build_payload(effect, r, g, b, brightness, speed)
        self.send(frame_set_a(s), 0.03)
        resp = self.send(frame_set_b(s), 0.15)
        return resp


if __name__ == '__main__':
    import sys
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    kb = Keyboard()
    st = kb.query_state()
    print('state before:', st)
    print('set green ->', kb.set_lighting(3, 0, 255, 0, st.get('brightness', 100), st.get('speed', 2))[:8].hex(' '))
    print('state after:', kb.query_state())
    if 'effect' in st:
        kb.set_lighting(st['effect'], st['r'], st['g'], st['b'], st['brightness'], st['speed'])
        print('restored:', kb.query_state())
    kb.close()
