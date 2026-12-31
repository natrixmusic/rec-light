# De proef met een echte DAW: Reaper op een Mac, met de app zoals ze in de DMG zit. Vier keer: als Mackie Control, als HUI, met de VST3 en met de Audio Unit.
# Gebruik: proef_reaper.py <app> <map voor het verslag> [soort ...]
import json, os, pathlib, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, HTTPServer
APP, MAP = (os.path.abspath(a) for a in sys.argv[1:3]); BIN = APP + '/Contents/MacOS/Rec-licht'; thuis = pathlib.Path.home(); os.makedirs(MAP, exist_ok=True)
REAPER = '/Applications/REAPER.app/Contents/MacOS/REAPER'; bron = thuis / 'Library/Application Support/REAPER'
ok, post = [], []
def t(n, v, x=''): ok.append(bool(v)); print('goed ' if v else 'FOUT ', n, '' if v else x, flush=True)
def foto(n): subprocess.run(['screencapture', '-x', '%s/reaper-%s.png' % (MAP, n)], timeout=20)
class H(BaseHTTPRequestHandler):
    def do_POST(s): post.append((time.time(), json.loads(s.rfile.read(int(s.headers['Content-Length']))))); s.send_response(200); s.send_header('Content-Length', '0'); s.end_headers()
    def do_GET(s): s.send_response(200); s.send_header('Content-Length', '2'); s.end_headers(); s.wfile.write(b'{}')
    def log_message(s, *a): pass
srv = HTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
inst = thuis / 'Library/Application Support/Rec-licht/instellingen.json'; inst.parent.mkdir(parents=True, exist_ok=True)
inst.write_text(json.dumps({'home_assistant': '127.0.0.1', 'poort': srv.server_port, 'webhook': 'proef'}))
print(subprocess.run([BIN, '--proef'], capture_output=True, text=True, timeout=60).stdout)
(bron / 'Scripts').mkdir(parents=True, exist_ok=True)
(bron / 'Scripts/__startup.lua').write_text((pathlib.Path(__file__).parent / 'reaper_proef.lua').read_text())
app = subprocess.Popen([BIN]); time.sleep(4); t('app draait', app.poll() is None)

def draai(soort, ini):
    """Start Reaper, wacht tot het script klaar is, en geeft het verslag met de tijd waarop elke regel kwam."""
    # zonder deze geluidsinstellingen vraagt Reaper de eerste keer welke geluidskaart het moet nemen, en wacht het op een antwoord
    (bron / 'reaper.ini').write_text('[REAPER]\nverchk=0\ncoreaudiobs=512\ncoreaudioindevnew=<default system devices>\ncoreaudiooutdevnew=<default system devices>\n' + ini)
    v = pathlib.Path(MAP) / ('reaper-%s.txt' % soort); v.write_text('')
    p = subprocess.Popen([REAPER, '-nosplash'], env=dict(os.environ, REC_SOORT=soort, REC_VERSLAG=str(v)), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    regels, start, gezien = [], time.time(), set()
    while time.time() < start + 100 and not any(r[1][0] == 'klaar' for r in regels):
        time.sleep(.05)
        nu = [r.split('\t') for r in v.read_text().splitlines()]
        for r in nu[len(regels):]: regels.append((time.time(), r)); print('   %5.1f' % (time.time() - start), ' '.join(r), flush=True)
        for s in (12, 30, 60, 95):
            if time.time() > start + s and s not in gezien and len(regels) < 3: gezien.add(s); foto('%s-wacht-%d' % (soort, s))
        if any(r[1][0] == 'opname' and time.time() > r[0] + 1.5 for r in regels) and 'rood' not in gezien:
            gezien.add('rood'); subprocess.run(['open', APP]); time.sleep(.6); foto(soort + '-opname')
    return p, regels

def kijk(soort, naam, waar, ini):
    print('===', naam); n = len(post)
    p, regels = draai(soort, ini)
    tijd = {r[0]: x for x, r in regels}; nieuw = post[n:] # Reaper schrijft het op, dit leest het om de 0,05 seconden: het seintje kan er net voor zijn
    print('   ', [('%.2f' % (x - tijd.get('opname', x)), d) for x, d in nieuw])
    t(naam + ': Reaper nam op', next((int(float(r[1])) for _, r in regels if r[0] == 'stand'), 0) & 4, regels[-6:])
    if 'opname' in tijd and 'stop' in tijd:
        aan = [x for x, d in nieuw if d['recording']]; uit = [x for x, d in nieuw if not d['recording']]
        t(naam + ': pas rood als de opname loopt', aan and -.5 < aan[0] - tijd['opname'] < 2.5 and all(x < tijd['stop'] for x in aan), 'aan %s' % aan)
        t(naam + ': de app weet waarvandaan', all(d['source'] == waar for _, d in nieuw if d['recording']) and aan, nieuw)
        t(naam + ': uit na de opname, en afspelen maakt het niet rood', uit and -.5 < uit[0] - tijd['stop'] < 2.5 and all(x < tijd['stop'] for x in aan), 'aan %s, uit %s' % (aan, uit)) # start de plugin pas net, dan zegt hij het soms samen met de app
    p.kill(); p.wait(); time.sleep(3)
    return regels

print('=== eerst kijken welke nummers Reaper aan de MIDI-poorten geeft')
p, regels = draai('kijk', ''); p.kill(); p.wait(); time.sleep(3)
def nummer(kant, hui): return next((r[1] for _, r in regels if r[0] == kant and 'Rec-licht' in r[2] and ('HUI' in r[2]) == hui), None)
nr = {(k, h): nummer(k, h) for k in ('midi-in', 'midi-uit') for h in (False, True)}
t('Reaper ziet beide panelen', all(nr.values()), nr)
if not all(nr.values()): app.terminate(); sys.exit('Reaper raakte niet ver genoeg, zie de foto\'s')
for soort in sys.argv[3:] or ['MCU', 'HUI', 'VST3', 'AU']:
    ini = 'csurf_cnt=1\ncsurf_0=%s 0 8 %s %s\n' % (soort, nr['midi-in', soort == 'HUI'], nr['midi-uit', soort == 'HUI']) if soort in ('MCU', 'HUI') else ''
    kijk(soort, {'MCU': 'Mackie Control', 'HUI': 'HUI', 'VST3': 'VST3 zonder paneel', 'AU': 'Audio Unit zonder paneel'}[soort], 'midi' if ini else 'daw', ini)
g = subprocess.run(['defaults', 'read', 'me.natrix.reclicht', 'gekoppeld'], capture_output=True, text=True).stdout
t('de app herkende Reaper', 'Reaper' in g, g)
app.terminate(); app.wait(10)
print('ALLES GOED' if all(ok) else 'ER ZIJN FOUTEN'); sys.exit(0 if all(ok) else 1)
