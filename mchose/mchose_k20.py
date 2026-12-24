"""MCHOSE K20 headset lighting controller (reverse-engineered HID protocol).

HID interface 3, report ID 0xBC, 16-byte reports via hidapi:
  Query state:  bc 11 00*14           -> IN bc 11 71 02 <mode> <bright> <param> 00 00 00 03 <effect> 00 <R> <G> <B>
  Set color:    bc 22 00 01 <G> <R> <B> 00*9
  Set mode:     bc 21 06 <mode> 00*12   (0 = off, 1..7 = lighting modes)
  Set effect:   bc 21 05 03 <value> 00*11 (observed changing byte 11: 1..3)
"""
import hid


class K20:
    def __init__(self):
        devs = hid.enumerate(0x3837, 0x60C4)
        if not devs:
            raise RuntimeError('MCHOSE K20 not found')
        # The 16-byte IN/OUT collection is the last one (Col03) on MI_03
        self.dev = hid.device()
        opened = False
        for d in reversed(devs):
            try:
                self.dev.open_path(d['path'])
                self.dev.set_nonblocking(0)
                # verify with a state query
                r = self._tx(bytes([0xBC, 0x11]) + b'\x00' * 14)
                if len(r) == 16 and r[0] == 0xBC and r[1] == 0x11:
                    opened = True
                    self._last = r
                    break
                self.dev.close()
            except Exception:
                try:
                    self.dev.close()
                except Exception:
                    pass
                self.dev = hid.device()
        if not opened:
            raise RuntimeError('K20 lighting HID interface not available')

    def close(self):
        try:
            self.dev.close()
        except Exception:
            pass

    def _tx(self, payload, timeout_ms=500):
        assert len(payload) == 16
        self.dev.write(payload)
        r = self.dev.read(16, timeout_ms=timeout_ms)
        return bytes(r) if r else b''

    def query_state(self):
        r = self._tx(bytes([0xBC, 0x11]) + b'\x00' * 14)
        if len(r) != 16 or r[0] != 0xBC:
            return {'raw': r.hex(' ')}
        return {'mode': r[4], 'brightness': r[5], 'param': r[6],
                'effect': r[11], 'r': r[13], 'g': r[14], 'b': r[15], 'raw': r}

    def set_color(self, r, g, b):
        p = bytes([0xBC, 0x22, 0x00, 0x01, g & 0xFF, r & 0xFF, b & 0xFF]) + b'\x00' * 9
        return self._tx(p)

    def set_mode(self, mode):
        p = bytes([0xBC, 0x21, 0x06, mode & 0xFF]) + b'\x00' * 12
        return self._tx(p)

    def set_detail(self, mode, brightness, cycle):
        """Set mode + brightness (0-100) + cycle (speed value, e.g. 156/56/41/26/16/11/9/6/4/2)."""
        p = bytes([0xBC, 0x21, 0x03, mode & 0xFF, brightness & 0xFF, cycle & 0xFF]) + b'\x00' * 10
        return self._tx(p)

    def set_effect(self, value):
        p = bytes([0xBC, 0x21, 0x05, 0x03, value & 0xFF]) + b'\x00' * 10
        return self._tx(p)


if __name__ == '__main__':
    import sys
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    d = K20()
    print(d.query_state())
    d.close()
