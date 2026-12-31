# Test het script tegen een nagebootste Live, een nagebootst Home Assistant, een nagebootste app en plugin.
import json, os, socket, sys, tempfile, threading, time, types
os.environ['HOME'] = tempfile.mkdtemp()  # nooit de echte instellingen raken
from http.server import BaseHTTPRequestHandler, HTTPServer
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
fw, cs = types.ModuleType('_Framework'), types.ModuleType('_Framework.ControlSurface')
class CS(object):
    def __init__(s, c): s.c = c; s.log = []
    def song(s): return s.c
    def log_message(s, *m): s.log.append(' '.join(map(str, m)))
    def show_message(s, m): s.log.append('balk: ' + m)
    def update_display(s): pass
    def disconnect(s): s.log.append('dicht')
cs.ControlSurface = CS; fw.ControlSurface = cs; sys.modules['_Framework'] = fw; sys.modules['_Framework.ControlSurface'] = cs
post = []
class H(BaseHTTPRequestHandler):
    def do_POST(s): post.append((s.path, json.loads(s.rfile.read(int(s.headers['Content-Length']))))); s.send_response(200); s.end_headers()
    def log_message(s, *a): pass
srv = HTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
def udp(poort=0):
    u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.bind(('127.0.0.1', poort)); u.settimeout(.05); return u
app, plug, plug2 = udp(47800), udp(), udp()
import RecLicht.rec_licht as M
M.HERHAAL, M.STIL, M.KIJK, M.BEGIN = .5, 1.0, .1, .4
class N: pass
def song():
    s = N(); s.record_mode = s.is_playing = s.is_counting_in = False; s.tracks = []
    for i in range(6):
        t = N(); t.playing_slot_index = -1; t.clip_slots = []
        for k in range(4):
            c = N(); c.is_recording = False; c.has_clip = True; c.clip = N(); c.clip.is_midi_clip = i % 2 == 0; c.clip.is_overdubbing = False; t.clip_slots.append(c)
        s.tracks.append(t)
    class G:  # groepsspoor zonder clips
        @property
        def playing_slot_index(self): raise RuntimeError('groep')
    s.tracks.append(G()); return s
s = song(); r = M.RecLicht(s); r.st.update(home_assistant='127.0.0.1', poort=srv.server_port, webhook='proef')
def loop(d):
    e = time.time() + d; mx = 0
    while time.time() < e: a = time.time(); r.update_display(); mx = max(mx, time.time() - a); time.sleep(.02)
    return mx
def tot(f, d=6.0):  # wachten tot het gebeurt: de bouwserver is soms traag
    e = time.time() + d
    while time.time() < e and not f(): r.update_display(); time.sleep(.02)
    return f()
def leeg(u):
    l = []
    try:
        while True: l.append(json.loads(u.recvfrom(2048)[0]))
    except socket.timeout: return l
def zeg(u, **m): u.sendto(json.dumps(m).encode(), ('127.0.0.1', 47799))
ok = []
def t(n, v): ok.append((n, bool(v)))
loop(.2); t('stil als er niets gebeurt', not post); t('hartslag naar de app', leeg(app)[-1]['van'] == 'script')
s.record_mode = True; loop(.2); t('opnameknop aan maar niet lopend: nog niets', not post)
s.is_counting_in = True; t('aftellen telt mee', tot(lambda: post and post[-1][1]['source'] == 'arrangement' and post[-1][0] == '/api/webhook/proef'))
s.is_counting_in = False; s.is_playing = True; loop(.15); n = len(post); t('herhaalt', tot(lambda: len(post) >= n + 2))
s.record_mode = False; t('stop', tot(lambda: post[-1][1]['opname'] is False)); n = len(post); loop(.7); t('geen herhaling na stop', len(post) == n)
s.tracks[3].playing_slot_index = 2; loop(.2); t('gewone clip speelt: niets', len(post) == n)
s.tracks[3].clip_slots[2].is_recording = True; t('clip neemt op', tot(lambda: post[-1][1]['source'] == 'session'))
s.tracks[3].clip_slots[2].is_recording = False; t('clip klaar', tot(lambda: post[-1][1]['opname'] is False))
s.tracks[2].playing_slot_index = 1; s.tracks[2].clip_slots[1].clip.is_overdubbing = True; t('midi overdub', tot(lambda: post[-1][1]['opname'] is True))
s.tracks[2].clip_slots[1].clip.is_overdubbing = False; tot(lambda: post[-1][1]['opname'] is False); n = len(post)
zeg(plug, van='plugin', id='a', opname=False); zeg(plug2, van='plugin', id='b', opname=False); loop(.1); t('nieuwe plugins krijgen meteen antwoord', leeg(plug) and leeg(plug2) and len(post) == n)
zeg(plug, van='plugin', id='a', opname=True, waar='hand'); t('knop in de plugin: rood', tot(lambda: post[-1][1] == {'recording': True, 'opname': True, 'source': 'hand', 'from': 'live'})); hand = leeg(plug2); t('ook de andere plugin wordt rood', any(m['waar'] == 'hand' for m in hand))
t('plugin verdwenen: vanzelf uit', tot(lambda: post[-1][1]['opname'] is False))
zeg(app, van='app', opname=False); loop(.3); n = len(post); s.record_mode = True; loop(.3); t('app draait: script stuurt niets naar Home Assistant', len(post) == n); t('maar vertelt het aan de app', leeg(app)[-1]['waar'] == 'arrangement')
zeg(app, van='app', opname=True, ha=False); t('app geraakt niet bij Home Assistant: script probeert het zelf', tot(lambda: len(post) > n)); zeg(app, van='app', opname=True, ha=True); loop(.4); n = len(post)
zeg(app, van='app', weg=True); t('app gaat dicht tijdens de opname: script neemt over', tot(lambda: len(post) > n) and post[-1][1]['opname'] is True)
app.sendto(b'rommel', ('127.0.0.1', 47799)); loop(.1); t('rommel doet niets', not r.fout)
r.disconnect(); e = time.time() + 5
while time.time() < e and post[-1][1]['opname']: time.sleep(.02)
t('Live sluit tijdens opname: uit', post[-1][1]['opname'] is False and r.log[-1] == 'dicht'); t('en de app weet het', leeg(app)[-1].get('weg') is True)
s = song(); r = M.RecLicht(s); r.st.update(home_assistant='10.255.255.1', poort=8123, webhook='x'); s.record_mode = s.is_playing = True; mx = loop(1.5); t('geen hapering zonder verbinding (%.1f ms)' % (mx * 1000), mx < .1)
r.st.update(home_assistant='127.0.0.1', poort=1); mx = loop(1.2); t('geweigerde verbinding (%.1f ms)' % (mx * 1000), mx < .1); t('fout een keer gelogd', sum('does not answer' in l for l in r.log) == 1); r.disconnect()
# het adres: gewijzigd terwijl Live draait, en een naam opzoeken mag Live nooit laten wachten
opgezocht = []
def traag(naam): opgezocht.append((naam, s.record_mode)); time.sleep(.3); return '127.0.0.1'
M.socket.gethostbyname = traag
pad = M.bestanden()[1]; os.makedirs(os.path.dirname(pad))
def bewaar(**k):
    with open(pad + '.nieuw', 'w') as f: json.dump(k, f)
    os.replace(pad + '.nieuw', pad); os.utime(pad, (time.time(), time.time() + len(opgezocht) + bewaar.n)); bewaar.n += 1
bewaar.n = 1
s = song(); r = M.RecLicht(s); t('standaard is er geen eigen adres', r.st['home_assistant'] == 'homeassistant.local' and r.adres() == '')
bewaar(home_assistant='127.0.0.1', poort=srv.server_port, webhook='nieuw'); r.gekeken = 0; loop(.1); n = len(post); s.record_mode = s.is_playing = True
t('gewijzigd adres werkt meteen, zonder Live te herstarten', tot(lambda: len(post) > n) and post[-1][0] == '/api/webhook/nieuw'); s.record_mode = False; tot(lambda: post[-1][1]['opname'] is False)
bewaar(home_assistant='huis.local', poort=srv.server_port, webhook='naam', ip='127.0.0.1', ip_van='huis.local'); r.gekeken = 0; loop(.7); n = len(post); s.record_mode = True; mx = loop(.3)
t('naam met bekend IP-adres: niets opzoeken', tot(lambda: len(post) > n) and post[-1][0] == '/api/webhook/naam' and not opgezocht and mx < .1); s.record_mode = False; tot(lambda: post[-1][1]['opname'] is False and not r.berichten)
bewaar(home_assistant='ander.local', poort=srv.server_port, webhook='x', ip='127.0.0.1', ip_van='huis.local'); r.gekeken = 0; s.record_mode = True; n = len(post); mx = loop(.8)
t('naam zonder IP-adres tijdens een opname: niet opzoeken, niet haperen (%.1f ms)' % (mx * 1000), not opgezocht and len(post) == n and mx < .1 and sum('not known yet' in l for l in r.log) == 1)
s.record_mode = False; t('in rust: een keer opzoeken', tot(lambda: opgezocht == [('ander.local', False)] and r.adres() == '127.0.0.1')); loop(.8); t('en daarna niet meer', len(opgezocht) == 1)
n = len(post); s.record_mode = True; t('en dan werkt het', tot(lambda: len(post) > n)); s.record_mode = False; tot(lambda: post[-1][1]['opname'] is False); r.disconnect()
bewaar(home_assistant='nog.local', poort=srv.server_port, webhook='x'); del opgezocht[:]; r = M.RecLicht(s); e = time.time() + 1.2
while time.time() < e: zeg(app, van='app', opname=False); loop(.1)
t('met de app erbij zoekt het script nooit zelf', not opgezocht); r.disconnect()
# de lampen hangen niet aan Home Assistant maar aan de app zelf
bewaar(home_assistant='127.0.0.1', poort=srv.server_port, webhook='x', wegen=['hue']); r = M.RecLicht(s); loop(.2); n = len(post); s.record_mode = True; loop(.7)
t('enkel Hue: het script stuurt niets naar Home Assistant', len(post) == n); t('en vraagt een keer om de app te openen', [l for l in r.log if 'open the Rec-licht app' in l] == ['balk: Rec-licht: open the Rec-licht app, it controls your lights'])
bewaar(home_assistant='127.0.0.1', poort=srv.server_port, webhook='x', wegen=['hue', 'ha']); r.gekeken = 0; t('allebei: dan wel', tot(lambda: len(post) > n)); s.record_mode = False; tot(lambda: post[-1][1]['opname'] is False)
bewaar(home_assistant='127.0.0.1', poort=srv.server_port, webhook='x', wegen=['hue'], taal='nl'); r.gekeken = 0; zeg(app, van='app', opname=False); loop(.3); n = len(post); leeg(app); s.record_mode = True; e = time.time() + 1 # de app stond al open
while time.time() < e: zeg(app, van='app', opname=True); loop(.1)
t('met de app erbij: gewoon stil', len(post) == n and not any('open de app' in l for l in r.log) and leeg(app)[-1]['opname'] is True); t('de app gaat dicht: dan vraagt hij het in het Nederlands', tot(lambda: any('open de app Rec-licht' in l for l in r.log)) and len(post) == n); r.disconnect()
for n, v in ok: print('goed ' if v else 'FOUT ', n)
sys.exit(sum(not v for n, v in ok))
