#!/usr/bin/env python3
"""Local hardware and application service for No Problem OS."""
import json, re, subprocess
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from functools import partial

HOST, PORT = '127.0.0.1', 8123

def run(*args, timeout=30):
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return p.returncode == 0, (p.stdout + p.stderr).strip()
    except Exception as e:
        return False, str(e)

def split_nm(line):
    return [x.replace('\\:', ':') for x in re.split(r'(?<!\\):', line)]

def wifi(d):
    if 'power' in d:
        run('nmcli', 'radio', 'wifi', 'on' if d['power'] else 'off')
    msg = ''
    if d.get('ssid'):
        args = ['nmcli', 'device', 'wifi', 'connect', str(d['ssid'])]
        if d.get('password'):
            args += ['password', str(d['password'])]
        ok, msg = run(*args, timeout=60)
    on = run('nmcli', 'radio', 'wifi')[1] == 'enabled'
    ok, out = run('nmcli', '-t', '-f', 'IN-USE,SSID', 'device', 'wifi', 'list')
    rows = [split_nm(x) for x in out.splitlines()] if ok else []
    return {'on': on, 'msg': msg, 'list': [{'id': r[1], 'name': r[1], 'active': r[0] == '*'} for r in rows if len(r) > 1 and r[1]]}

def bluetooth(d):
    if 'power' in d:
        run('bluetoothctl', 'power', 'on' if d['power'] else 'off')
    msg, mac = '', str(d.get('id', ''))
    if re.fullmatch(r'(?i)[0-9a-f]{2}(:[0-9a-f]{2}){5}', mac):
        run('bluetoothctl', 'pair', mac, timeout=40)
        run('bluetoothctl', 'trust', mac)
        msg = run('bluetoothctl', 'connect', mac, timeout=40)[1]
    on = 'Powered: yes' in run('bluetoothctl', 'show')[1]
    if on and d.get('scan'):
        run('bluetoothctl', '--timeout', '8', 'scan', 'on', timeout=12)
    found = re.findall(r'^Device (\S+) (.*)$', run('bluetoothctl', 'devices')[1], re.M)
    conn = run('bluetoothctl', 'devices', 'Connected')[1]
    return {'on': on, 'msg': msg, 'list': [{'id': m, 'name': n, 'active': m in conn} for m, n in found] if on else []}

def api(path, d):
    if path == 'wifi': return wifi(d)
    if path == 'bt': return bluetooth(d)
    if path == 'system':
        _, model = run('cat', '/etc/os-release')
        _, kernel = run('uname', '-r')
        _, modem = run('mmcli', '-L')
        return {'os': next((x.split('=',1)[1].strip('"') for x in model.splitlines() if x.startswith('PRETTY_NAME=')), 'Linux'), 'kernel': kernel, 'modem': modem or 'No modem detected'}
    if path == 'packages':
        ok, out = run('apk', 'info')
        return {'ok': ok, 'packages': out.splitlines() if ok else [], 'msg': '' if ok else out}
    if path == 'install':
        names = d.get('packages', [])
        if not isinstance(names, list) or not names or len(names) > 8:
            return {'ok': False, 'msg': 'Choose between 1 and 8 package names.'}
        if any(not isinstance(x, str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9+_.-]{0,63}', x) for x in names):
            return {'ok': False, 'msg': 'Invalid package name.'}
        ok, out = run('doas', 'apk', 'add', *names, timeout=300)
        return {'ok': ok, 'msg': out or ('Packages installed.' if ok else 'Installation failed.')}
    if path == 'hangup':
        return {'msg': run('mmcli', '-m', 'any', '--voice-hangup-all')[1]}
    if path in ('call', 'sms'):
        num = str(d.get('number', '')).replace(' ', '')
        if not re.fullmatch(r'\+?[0-9*#]{2,20}', num): return {'msg': 'Enter a valid phone number.'}
        if path == 'call':
            ok, out = run('mmcli', '-m', 'any', '--voice-create-call=number=' + num)
            kind, flag = 'Call', '--start'
        else:
            message = str(d.get('text', ''))[:500]
            # mmcli's key-value parser accepts single-quoted values; escape its delimiters.
            safe = message.replace('\\', '\\\\').replace("'", "\\'").replace('\n', ' ')
            ok, out = run('mmcli', '-m', 'any', f"--messaging-create-sms=number='{num}',text='{safe}'")
            kind, flag = 'SMS', '--send'
        m = re.search(r'/org/freedesktop/ModemManager1/%s/\d+' % kind, out)
        if not (ok and m): return {'msg': out or 'No compatible cellular modem found.'}
        ok, out = run('mmcli', '-o' if kind == 'Call' else '-s', m[0], flag, timeout=60)
        return {'msg': out or ('Command sent.' if ok else 'Operation failed.')}
    if path == 'terminal':
        for command in (['foot'], ['xterm']):
            try:
                subprocess.Popen(command); return {'msg': 'Terminal opened.'}
            except FileNotFoundError: pass
        return {'msg': 'No terminal installed. Install foot from App Store.'}
    if path == 'browser':
        for command in (['chromium', '--no-first-run', '--new-window', 'https://duckduckgo.com'], ['chromium-browser', '--no-first-run', '--new-window', 'https://duckduckgo.com']):
            try:
                subprocess.Popen(command); return {'msg': 'Browser opened.'}
            except FileNotFoundError: pass
        return {'msg': 'Chromium is not installed. Install it from App Store.'}
    return {'msg': 'Unknown request.'}

class Handler(SimpleHTTPRequestHandler):
    def do_POST(self):
        if self.headers.get('Host') != f'{HOST}:{PORT}' or self.headers.get('X-NP') != '1':
            return self.send_error(403)
        try:
            length = int(self.headers.get('Content-Length', '0'))
            if length > 65536: return self.send_error(413)
            data = json.loads(self.rfile.read(length) or b'{}')
            result = api(self.path.strip('/'), data)
            payload = json.dumps(result).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Content-Length', str(len(payload)))
            self.end_headers(); self.wfile.write(payload)
        except Exception as e:
            payload = json.dumps({'msg': f'Service error: {e}'}).encode()
            self.send_response(500); self.send_header('Content-Type', 'application/json'); self.end_headers(); self.wfile.write(payload)

ThreadingHTTPServer((HOST, PORT), partial(Handler, directory='/usr/share/noproblem')).serve_forever()
