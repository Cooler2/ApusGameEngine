#!/bin/bash
# Linux, from the repository root: bash tests/sdl_pointer_smoke.sh
# Requires Xvfb, xauth, libXtst, Python 3 and the usual SDL/Mesa demo dependencies.
# Use a private display. Only inspect the UI through Robot, send mouse input via X11.
set -eu
cd "$(dirname "$0")/.."
bash build.sh WindowLab
exec xvfb-run -a -s '-screen 0 1680x940x24' python3 -E - <<'PY'
import ctypes as c
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

x11 = c.CDLL('libX11.so.6')
xt = c.CDLL('libXtst.so.6')
x11.XOpenDisplay.restype = c.c_void_p
display = c.c_void_p(x11.XOpenDisplay(None))
if not display:
    raise RuntimeError('No X display')
root = x11.XDefaultRootWindow(display)
title_atom = x11.XInternAtom(display, b'_NET_WM_NAME', 0)


def sync():
    x11.XSync(display, 0)
    time.sleep(.2)


def move(x, y):
    xt.XTestFakeMotionEvent(display, -1, x, y, 0)
    sync()


def button(down):
    xt.XTestFakeButtonEvent(display, 1, int(down), 0)
    sync()


def window_id(title):
    # Xvfb has no window manager, so SDL windows are direct children of the root.
    ids = c.POINTER(c.c_ulong)()
    count = c.c_uint()
    parent, actual, size, remaining = (c.c_ulong() for _ in range(4))
    fmt = c.c_int()
    x11.XQueryTree(display, root, c.byref(actual), c.byref(parent), c.byref(ids), c.byref(count))
    try:
        for i in range(count.value):
            name = c.c_char_p()
            x11.XGetWindowProperty(display, ids[i], title_atom, 0, 256, 0, 0,
                                   c.byref(actual), c.byref(fmt), c.byref(size),
                                   c.byref(remaining), c.byref(name))
            value = name.value
            if name:
                x11.XFree(name)
            if value == title.encode():
                return ids[i]
    finally:
        if ids:
            x11.XFree(ids)


def place(title, x):
    for _ in range(100):
        win = window_id(title)
        if win:
            x11.XMoveWindow(display, win, x, 100)
            x11.XRaiseWindow(display, win)
            sync()
            x11.XSetInputFocus(display, win, 2, 0)
            sync()
            return
        time.sleep(.05)
    raise RuntimeError('Window did not appear: ' + title)


def request(cmd, **params):
    ticket = str(time.monotonic_ns())
    req, reply = Path('request.tmp'), Path('robot_out.txt')
    req.write_text(f'ID: {ticket}\nCMD: {cmd}\n' +
                   ''.join(f'{k}: {v}\n' for k, v in params.items()) + '===\n')
    req.replace('robot_in.txt')
    for _ in range(200):
        time.sleep(.05)
        if app.poll() is not None:
            raise RuntimeError(f'WindowLab exited with {app.returncode}')
        if reply.exists():
            text = reply.read_text(encoding='utf-8-sig')
            if ticket in text and '===' in text:
                assert 'STATUS: OK' in text, text
                return dict(line.split(': ', 1) for line in text.splitlines() if ': ' in line)
    raise RuntimeError('Robot timeout: ' + cmd)


def rect(name):
    return map(int, request('ui.element', NAME=name)['globalRect'].split(','))


def check_hover(expected):
    actual = request('ui.element', NAME=r'Windows\New')['underMouse']
    assert actual == expected, f'Main hover: expected {expected}, got {actual}'


def slider():
    value = request('ui.element', NAME=r'DPI\Scroll')['scrollSlider']
    return tuple(map(float, value.split('..')))


def test():
    request('windows')
    place('WindowLab', 80)
    left, top, right, bottom = rect(r'Windows\New')
    x, y = (left + right) // 2, 100 + (top + bottom) // 2
    move(80 + x, y)
    check_hover('true')
    request('signal', EVENT=r'Demo\Cmd\NewWindow')
    place('Tool 1', 940)
    move(940 + x, y)  # same local coordinates in a different window
    check_hover('false')
    move(80 + x, y)
    check_hover('true')
    place('Tool 1', 80)
    move(81 + x, y)
    check_hover('false')
    place('Tool 1', 940)
    place('WindowLab', 80)
    check_hover('true')

    left, top, right, bottom = rect(r'Tab\DPI')
    move(80 + (left + right) // 2, 100 + (top + bottom) // 2)
    button(True)
    button(False)
    left, top, right, bottom = rect(r'DPI\Scroll')
    x = 80 + (left + right) // 2
    move(x, 100 + top + 15)
    button(True)
    move(x, 100 + (top + bottom) // 2)
    middle = slider()
    assert 0 < middle[0] < middle[1] < 1, f'Thumb did not move: {middle}'
    move(x, 20)
    assert slider()[0] == 0, 'Dragging above the window should reach the top'
    move(x, 760)
    end = slider()
    assert end[1] == 1, 'Dragging below the window should reach the bottom'
    button(False)
    move(x, 100 + top + 25)
    assert slider() == end, 'Drag continued after release outside the window'
    request('signal', EVENT=r'Engine\Cmd\Exit')
    assert app.wait(10) == 0


with tempfile.TemporaryDirectory() as tmp:
    demo = shutil.copy('demo/2-features/WindowLab/WindowLab', tmp)
    os.chdir(tmp)
    with subprocess.Popen([demo, '-ROBOT'], env=dict(os.environ, SDL_VIDEODRIVER='x11')) as app:
        try:
            test()
        finally:
            if app.poll() is None:
                app.kill()
print('Testing SDL pointer input... OK')
PY
