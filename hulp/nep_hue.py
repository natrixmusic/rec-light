# Een nagebootste Hue Bridge voor de proef: HTTPS met een eigen certificaat, een knop om op te drukken, en lampen die onthouden hoe ze staan.
# Ze weigert wat een echte bridge ook weigert, en een lamp die uit is, luistert niet naar kleur of helderheid.
import copy, json, os, socket, ssl, subprocess, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
GAMUT = {'red': {'x': .6915, 'y': .3083}, 'green': {'x': .17, 'y': .7}, 'blue': {'x': .1532, 'y': .0475}}
def id(n): return '00000000-0000-4000-8000-%012d' % n
def kleurlamp(n, naam, aan, sterkte, xy=None, mirek=None):
    return dict(id=id(n), type='light', owner={'rid': id(n + 100), 'rtype': 'device'}, metadata={'name': naam, 'archetype': 'sultan_bulb'}, on={'on': aan}, dimming={'brightness': float(sterkte), 'min_dim_level': .2},
                color={'xy': {'x': (xy or (.4, .4))[0], 'y': (xy or (.4, .4))[1]}, 'gamut': GAMUT, 'gamut_type': 'C'}, color_temperature={'mirek': mirek, 'mirek_valid': mirek is not None}, dynamics={'status': 'none', 'speed': 0.0}, effects={'status': 'no_effect'})
class Brug:
    """nummer: het nummer van de bridge. Een andere Brug heeft een ander certificaat, tenzij je dat van een vorige meegeeft."""
    def __init__(b, nummer='001788fffe23a1b2', poort=0, vorige=None, adres='127.0.0.1'):
        b.nummer, b.sleutel, b.gedrukt, b.log, b.sleutels, b.dnssd = nummer, 'proefsleutel-0123456789', 0.0, [], [], None
        b.open = set(); b.lampen = vorige.lampen if vorige else {l['id']: l for l in (kleurlamp(1, 'Links', True, 40, xy=(.2, .15)), kleurlamp(2, 'Rechts', True, 75.5, mirek=366), kleurlamp(3, 'Deur', False, 20, xy=(.3, .6)), kleurlamp(4, 'Keuken', True, 60, mirek=300),
            dict(id=id(5), type='light', owner={'rid': id(105), 'rtype': 'device'}, metadata={'name': 'REC-bord', 'archetype': 'plug'}, on={'on': False}))}
        b.cert = vorige.cert if vorige else os.path.join(tempfile.mkdtemp(), 'bridge.pem')
        if not vorige:
            subprocess.run(['openssl', 'req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-days', '3650', '-subj', '/C=NL/O=Philips Hue/CN=' + nummer, '-keyout', b.cert + '.k', '-out', b.cert + '.c'], check=True, capture_output=True)
            open(b.cert, 'w').write(open(b.cert + '.k').read() + open(b.cert + '.c').read())
        class H(BaseHTTPRequestHandler):
            protocol_version = 'HTTP/1.1'
            def setup(s): b.open.add(s.request); super().setup()
            def antwoord(s, code, o): d = json.dumps(o).encode(); s.send_response(code); s.send_header('Content-Type', 'application/json'); s.send_header('Content-Length', str(len(d))); s.end_headers(); s.wfile.write(d)
            def doe(s): n = int(s.headers.get('Content-Length') or 0); s.antwoord(*b.vraag(s.command, s.path, json.loads(s.rfile.read(n)) if n else None, s.headers.get('hue-application-key')))
            do_GET = do_PUT = do_POST = doe
            def log_message(s, *a): pass
        class S(ThreadingHTTPServer):
            daemon_threads = True
            def handle_error(s, *a): pass
        b.srv = S((adres, poort), H); b.poort = b.srv.server_port
        c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(b.cert); b.srv.socket = c.wrap_socket(b.srv.socket, server_side=True, do_handshake_on_connect=False)
        threading.Thread(target=b.srv.serve_forever, daemon=True).start()
    def meld(b): b.dnssd = subprocess.Popen(['dns-sd', '-R', 'Hue Bridge - ' + b.nummer[-6:].upper(), '_hue._tcp', 'local', str(b.poort), 'bridgeid=' + b.nummer, 'modelid=BSB002'], stdout=subprocess.DEVNULL)
    def stop(b):
        if b.dnssd: b.dnssd.terminate(); b.dnssd = None
        b.srv.shutdown(); b.srv.server_close()
        for s in list(b.open): # ook wie nog verbonden was, moet merken dat ze weg is
            try: s.shutdown(socket.SHUT_RDWR)
            except OSError: pass
    def druk(b): b.gedrukt = time.time()
    def rood(b): return {l['metadata']['name'] for l in b.lampen.values() if l['on']['on'] and ('color' not in l or abs(l['color']['xy']['x'] - .6915) < .01)}
    def foto(b): return copy.deepcopy(b.lampen)
    def vraag(b, m, pad, o, sleutel):
        b.log.append((m, pad, o)); b.sleutels.append(sleutel)
        if pad == '/api/config': return 200, {'name': 'Hue Bridge', 'bridgeid': b.nummer.upper(), 'modelid': 'BSB002', 'swversion': '1973150020', 'apiversion': '1.73.0'}
        if pad == '/api' and m == 'POST':
            if time.time() - b.gedrukt > 30: return 200, [{'error': {'type': 101, 'address': '', 'description': 'link button not pressed'}}]
            return 200, [{'success': {'username': b.sleutel}}]
        w = pad.split('/')
        if w[1:4] != ['clip', 'v2', 'resource']: return 404, {'errors': [{'description': 'Not Found'}], 'data': []}
        if sleutel != b.sleutel: return 403, {'errors': [{'description': 'unauthorized user'}], 'data': []}
        goed = lambda l: (200, {'errors': [], 'data': l}); fout = lambda t, c=400: (c, {'errors': [{'description': t}], 'data': []})
        if m == 'GET':
            if w[4] == 'light': return goed(list(b.lampen.values()))
            if w[4] == 'device': return goed([{'id': l['owner']['rid'], 'type': 'device', 'metadata': l['metadata']} for l in b.lampen.values()])
            if w[4] == 'room': return goed([{'id': id(200 + i), 'type': 'room', 'metadata': {'name': n}, 'children': [{'rid': id(100 + k), 'rtype': 'device'} for k in wie]} for i, (n, wie) in enumerate((('Studio', (1, 2, 5)), ('Gang', (3,))))])
            if w[4] in ('bridge', 'scene'): return goed([])
            return fout('Not Found', 404)
        l = b.lampen.get(w[5]) if w[4] == 'light' and len(w) == 6 else None
        if l is None: return fout('Not Found', 404)
        for k in o:
            if k not in l: return fout('invalid property ' + k)
        if 'on' in o: l['on'] = {'on': bool(o['on']['on'])}
        waarschuw = []
        if 'dimming' in o:
            s = float(o['dimming']['brightness'])
            if not 0 < s <= 100: return fout('brightness out of range')
            if l['on']['on']: l['dimming']['brightness'] = s
        if 'color' in o:
            p = o['color']['xy']
            if not (0 <= p['x'] <= 1 and 0 <= p['y'] <= 1): return fout('xy out of range')
            if l['on']['on']: l['color']['xy'] = {'x': p['x'], 'y': p['y']}; l['color_temperature'] = {'mirek': None, 'mirek_valid': False}
        if 'color_temperature' in o:
            if not 50 <= o['color_temperature']['mirek'] <= 1000: return fout('mirek out of range')
            if l['on']['on']: l['color_temperature'] = {'mirek': o['color_temperature']['mirek'], 'mirek_valid': True}; l['color']['xy'] = {'x': .4, 'y': .4}
        if 'on' in l and not l['on']['on'] and len(o) > 2: waarschuw = [{'description': 'device (light) %s is "soft off", command may not have effect' % w[5]}]
        return (207 if waarschuw else 200), {'errors': waarschuw, 'data': [{'rid': w[5], 'rtype': 'light'}]}
def ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try: s.connect(('192.0.2.1', 9)); return s.getsockname()[0]
    except OSError: return '127.0.0.1'
    finally: s.close()
