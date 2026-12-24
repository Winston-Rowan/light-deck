"""CLI bridge used by msi-rgb-server.ps1 to control MCHOSE devices.

Usage (run with D:\\Python_venv\\mchose\\Scripts\\python.exe):
  mchose_bridge.py state
  mchose_bridge.py kb-set <effect> <r> <g> <b> <brightness> <speed>
  mchose_bridge.py k20-set <mode> <r> <g> <b>
  mchose_bridge.py k20-apply <mode> <r> <g> <b> <brightness> <cycle>
  mchose_bridge.py kb-off | kb-on | k20-off | k20-on
  mchose_bridge.py off | on | status

Prints one JSON object to stdout.
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_DIR = os.path.join(ROOT, 'out')
BACKUP = os.path.join(OUT_DIR, 'mchose-backup.json')

from mchose_kb import Keyboard  # noqa: E402
from mchose_k20 import K20  # noqa: E402

KB_OFF_EFFECT = 0x11  # static/direct effect with RGB 0,0,0 == lights off (captured from HUB)


def _kb_state():
    try:
        kb = Keyboard()
        try:
            st = kb.query_state()
        finally:
            kb.close()
        if not isinstance(st, dict) or 'effect' not in st:
            return {'available': False, 'error': 'no response from Mix 87 keyboard'}
        return {'available': True, 'effect': st['effect'], 'brightness': st['brightness'],
                'speed': st['speed'], 'r': st['r'], 'g': st['g'], 'b': st['b']}
    except Exception as e:
        return {'available': False, 'error': str(e)}


def _k20_state():
    try:
        d = K20()
        try:
            st = d.query_state()
        finally:
            d.close()
        if not isinstance(st, dict) or 'mode' not in st:
            return {'available': False, 'error': 'no response from K20'}
        return {'available': True, 'mode': st['mode'], 'brightness': st['brightness'],
                'param': st['param'], 'effect': st['effect'],
                'r': st['r'], 'g': st['g'], 'b': st['b']}
    except Exception as e:
        return {'available': False, 'error': str(e)}


def _load_backup():
    try:
        with open(BACKUP, 'r', encoding='utf-8-sig') as f:
            return json.load(f)
    except Exception:
        return {}


def _save_backup(data):
    try:
        os.makedirs(OUT_DIR, exist_ok=True)
        with open(BACKUP, 'w', encoding='utf-8') as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
    except Exception:
        pass


def kb_set(effect, r, g, b, brightness, speed):
    kb = Keyboard()
    try:
        kb.set_lighting(int(effect), int(r), int(g), int(b), int(brightness), int(speed))
    finally:
        kb.close()
    time.sleep(0.15)
    return _kb_state()


def kb_off(save=True):
    st = _kb_state()
    if st.get('available'):
        already_off = st.get('effect') == KB_OFF_EFFECT and (st.get('r', 0) + st.get('g', 0) + st.get('b', 0)) == 0
        if already_off:
            return st
        if save:
            bk = _load_backup()
            bk['kb'] = {k: st[k] for k in ('effect', 'brightness', 'speed', 'r', 'g', 'b')}
            _save_backup(bk)
        kb_set(KB_OFF_EFFECT, 0, 0, 0, st.get('brightness', 100), st.get('speed', 2))
    return _kb_state()


def kb_on():
    bk = _load_backup().get('kb')
    if not bk:
        return {'ok': False, 'error': 'no keyboard backup'}
    kb_set(bk['effect'], bk['r'], bk['g'], bk['b'], bk['brightness'], bk['speed'])
    return _kb_state()


def k20_set(mode, r, g, b):
    d = K20()
    try:
        d.set_color(int(r), int(g), int(b))
        time.sleep(0.08)
        d.set_mode(int(mode))
    finally:
        d.close()
    time.sleep(0.15)
    return _k20_state()


def k20_apply(mode, r, g, b, brightness, cycle):
    """Set color + mode + detail (brightness/cycle last because a mode switch resets them)."""
    d = K20()
    try:
        d.set_color(int(r), int(g), int(b))
        time.sleep(0.08)
        d.set_mode(int(mode))
        time.sleep(0.08)
        d.set_detail(int(mode), int(brightness), int(cycle))
    finally:
        d.close()
    time.sleep(0.15)
    return _k20_state()


def k20_off(save=True):
    st = _k20_state()
    if st.get('available'):
        if st.get('mode') == 0:
            return st
        if save:
            bk = _load_backup()
            bk['k20'] = {k: st[k] for k in ('mode', 'r', 'g', 'b')}
            _save_backup(bk)
        d = K20()
        try:
            d.set_mode(0)
        finally:
            d.close()
        time.sleep(0.15)
    return _k20_state()


def k20_on():
    bk = _load_backup().get('k20')
    if not bk:
        return {'ok': False, 'error': 'no speaker backup'}
    k20_set(bk['mode'], bk['r'], bk['g'], bk['b'])
    return _k20_state()


def all_state():
    return {'ok': True, 'kb': _kb_state(), 'k20': _k20_state()}


def main(argv):
    if len(argv) < 1:
        print(json.dumps({'ok': False, 'error': 'missing action'}))
        return 1
    act = argv[0]
    try:
        if act == 'state' or act == 'status':
            print(json.dumps(all_state(), ensure_ascii=False))
        elif act == 'kb-set':
            eff, r, g, b, bright, speed = (int(x) for x in argv[1:7])
            print(json.dumps({'ok': True, 'kb': kb_set(eff, r, g, b, bright, speed)}, ensure_ascii=False))
        elif act == 'k20-set':
            mode, r, g, b = (int(x) for x in argv[1:5])
            print(json.dumps({'ok': True, 'k20': k20_set(mode, r, g, b)}, ensure_ascii=False))
        elif act == 'k20-apply':
            mode, r, g, b, bright, cycle = (int(x) for x in argv[1:7])
            print(json.dumps({'ok': True, 'k20': k20_apply(mode, r, g, b, bright, cycle)}, ensure_ascii=False))
        elif act == 'kb-off':
            print(json.dumps({'ok': True, 'kb': kb_off(True)}, ensure_ascii=False))
        elif act == 'kb-on':
            print(json.dumps({'ok': True, 'kb': kb_on()}, ensure_ascii=False))
        elif act == 'k20-off':
            print(json.dumps({'ok': True, 'k20': k20_off(True)}, ensure_ascii=False))
        elif act == 'k20-on':
            print(json.dumps({'ok': True, 'k20': k20_on()}, ensure_ascii=False))
        elif act == 'off':
            # Save both states first, then turn both off (kb first, k20 second)
            kb_off(True)
            k20_off(True)
            print(json.dumps({'ok': True, 'kb': _kb_state(), 'k20': _k20_state()}, ensure_ascii=False))
        elif act == 'on':
            kb_on()
            k20_on()
            print(json.dumps({'ok': True, 'kb': _kb_state(), 'k20': _k20_state()}, ensure_ascii=False))
        else:
            print(json.dumps({'ok': False, 'error': 'unknown action: ' + act}))
            return 1
    except Exception as e:
        print(json.dumps({'ok': False, 'error': str(e)}, ensure_ascii=False))
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
