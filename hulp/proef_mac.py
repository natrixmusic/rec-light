# De echte proef op een Mac: de gebouwde app, het echte script met een nagebootste Live, een nagebootst Home Assistant en echte MIDI.
import json, os, pathlib, shutil, socket, subprocess, sys, threading, time, types
from http.server import BaseHTTPRequestHandler, HTTPServer
APP = os.path.abspath(sys.argv[1]); BIN = APP + '/Contents/MacOS/Rec-licht'; thuis = pathlib.Path.home(); ok = []
def t(n, v, x=''): ok.append(bool(v)); print('goed ' if v else 'FOUT ', n, '' if v else x, flush=True)
post = []
class H(BaseHTTPRequestHandler):
    def do_POST(s): post.append((s.path, json.loads(s.rfile.read(int(s.headers['Content-Length']))), time.time())); s.send_response(200); s.send_header('Content-Length', '0'); s.end_headers()
    def do_GET(s): s.send_response(200); s.send_header('Content-Length', '2'); s.end_headers(); s.wfile.write(b'{}')
    def log_message(s, *a): pass
srv = HTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
inst = thuis / 'Library/Application Support/Rec-licht/instellingen.json'; inst.parent.mkdir(parents=True, exist_ok=True)
inst.write_text(json.dumps({'home_assistant': '127.0.0.1', 'poort': srv.server_port, 'webhook': 'proef'}))
# Live zoals op een echte Mac: een Library.cfg die naar een User Library op een andere plaats wijst
ul = thuis / 'Music/Mijn Ableton/User Library'; ul.mkdir(parents=True, exist_ok=True)
for v, p in (('Live 11.3.4', '/bestaat/niet'), ('Live 12.4.5', str(ul.parent) + '/')):
    m = thuis / 'Library/Preferences/Ableton' / v; m.mkdir(parents=True, exist_ok=True)
    (m / 'Library.cfg').write_text('<Ableton><ContentLibrary><UserLibrary><LibraryProject Id="0"><ProjectName Value="User Library" /><ProjectPath Value="%s" /></LibraryProject></UserLibrary></ContentLibrary></Ableton>' % p)
subprocess.run(['xattr', '-w', '-r', 'com.apple.quarantine', '0081;00000000;Safari;', APP + '/Contents/Resources'], check=False) # alsof het gedownload is
u = subprocess.run([BIN, '--proef'], capture_output=True, text=True, timeout=60); print(u.stdout, u.stderr[-600:])
sc = ul / 'Remote Scripts/RecLicht'; pl = thuis / 'Library/Audio/Plug-Ins/VST3/Rec-licht.vst3'; au = thuis / 'Library/Audio/Plug-Ins/Components/Rec-licht.component'
t('script staat in de juiste User Library', (sc / 'rec_licht.py').exists() and (sc / '__init__.py').exists(), list(ul.rglob('*')))
t('plugin staat in de VST3-map', (pl / 'Contents/MacOS/Rec-licht').exists() or pathlib.Path('/Library/Audio/Plug-Ins/VST3/Rec-licht.vst3').exists())
t('Audio Unit staat in de Components-map', (au / 'Contents/MacOS/Rec-licht').exists())
t('geen downloadvlag meer', not subprocess.run(['xattr', '-lr', str(pl), str(au), str(sc)], capture_output=True, text=True).stdout.count('quarantine'))
t('handtekening van de plugins klopt', all(subprocess.run(['codesign', '--verify', '--strict', str(p)], capture_output=True).returncode == 0 for p in (pl, au)))
print('mee opstarten op de bouwserver:', 'ja' if 'start mee: 1' in u.stdout else 'nee, dat kan hier niet nagekeken worden')
# alsof er nog een vorige versie staat: de app vernieuwt plugin en script zelf bij het opstarten
import plistlib
pl_echt = pl if pl.exists() else pathlib.Path('/Library/Audio/Plug-Ins/VST3/Rec-licht.vst3'); info = pl_echt / 'Contents/Info.plist'; vers = plistlib.loads(info.read_bytes())['CFBundleShortVersionString']; tekst = (sc / 'rec_licht.py').read_text()
shutil.rmtree(au); info.write_bytes(plistlib.dumps(dict(plistlib.loads(info.read_bytes()), CFBundleShortVersionString='1.0.0'))); (sc / 'rec_licht.py').write_text(tekst.replace("VERSIE = '", "VERSIE = '0."))
def voorkeur(k): return subprocess.run(['defaults', 'read', 'me.natrix.reclicht', k], capture_output=True, text=True).stdout.strip()
app = subprocess.Popen([BIN], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE); time.sleep(5); t('app draait', app.poll() is None, app.stderr.read() if app.poll() is not None else '')
t('oude plugin en script vanzelf vernieuwd', (sc / 'rec_licht.py').read_text() == tekst and plistlib.loads(info.read_bytes())['CFBundleShortVersionString'] == vers and subprocess.run(['codesign', '--verify', '--strict', str(pl_echt)], capture_output=True).returncode == 0, vers)
t('en de Audio Unit, die er vroeger niet was, staat er nu bij', (au / 'Contents/MacOS/Rec-licht').exists())
tw = subprocess.run([BIN], capture_output=True, timeout=20); t('een tweede app sluit zichzelf', tw.returncode == 0 and app.poll() is None)
t('nieuw op deze Mac: Home Assistant gevonden, en hij start niet ongevraagd mee op', voorkeur('ooitThuis') == '1' and voorkeur('startMee') == '' and voorkeur('lampen') == '', [voorkeur(k) for k in ('ooitThuis', 'startMee', 'lampen')])
# het echte script, zoals het geplaatst is
fw, cs = types.ModuleType('_Framework'), types.ModuleType('_Framework.ControlSurface')
class CS(object):
    def __init__(s, c): s.c = c; s.log = []
    def song(s): return s.c
    def log_message(s, *m): s.log.append(' '.join(map(str, m)))
    def show_message(s, m): pass
    def update_display(s): pass
    def disconnect(s): pass
cs.ControlSurface = CS; sys.modules.update({'_Framework': fw, '_Framework.ControlSurface': cs}); sys.path.insert(0, str(sc.parent)); sys.dont_write_bytecode = True
import RecLicht
song = types.SimpleNamespace(record_mode=False, is_playing=True, is_counting_in=False, tracks=[]); live = RecLicht.create_instance(song)
def loop(d):
    e = time.time() + d
    while time.time() < e: live.update_display(); time.sleep(.05)
loop(2.5); t('script kent de app', live.app_tijd > 0); n = len(post)
song.record_mode = True; loop(1.0); t('opname in Live: 1 seintje, van de app', len(post) == n + 1 and post[-1][1] == {'recording': True, 'opname': True, 'source': 'arrangement', 'from': 'app'}, post[n:])
loop(16); t('na 15 seconden herhaald', len(post) == n + 2, len(post) - n)
song.record_mode = False; loop(1.0); t('opname gestopt: uit', post[-1][1]['recording'] is False and len(post) == n + 3, post[n:])
try:
    import mido
    uit, terug, huit, hterug = mido.open_output('Rec-licht'), mido.open_input('Rec-licht'), mido.open_output('Rec-licht HUI'), mido.open_input('Rec-licht HUI'); n = len(post)
    def antwoord(poort, s=1.0):
        e = time.time() + s
        while time.time() < e:
            m = poort.poll()
            if m: return m
            time.sleep(.01)
    uit.send(mido.Message('note_on', note=95, velocity=127)); time.sleep(1); t('Mackie Control: rood', len(post) == n + 1 and post[-1][1]['source'] == 'midi', post[n:])
    uit.send(mido.Message('note_on', note=95, velocity=0)); time.sleep(1); t('Mackie Control: uit', post[-1][1]['recording'] is False)
    uit.send(mido.Message('sysex', data=[0x7F, 0x7F, 6, 6])); time.sleep(1); t('MMC Record Strobe: rood', post[-1][1]['recording'] is True)
    uit.send(mido.Message('sysex', data=[0x7F, 0x7F, 6, 1])); time.sleep(1); t('MMC Stop: uit', post[-1][1]['recording'] is False)
    uit.send(mido.Message('sysex', data=[0, 0, 0x66, 0x14, 0])); a = antwoord(terug); t('een DAW vraagt wie er is: een Mackie Control', a and a.type == 'sysex' and a.data[:5] == (0, 0, 0x66, 0x14, 1) and len(a.data) == 16, a)
    n = len(post); huit.send(mido.Message('note_on', note=0, velocity=0)); a = antwoord(hterug); t('HUI: antwoord op de ping van Pro Tools', a and (a.type, a.note, a.velocity) == ('note_on', 0, 127), a)
    def lampje(poort, aan): huit.send(mido.Message('control_change', control=0x0C, value=0x0E)); huit.send(mido.Message('control_change', control=0x2C, value=poort + (0x40 if aan else 0)))
    for k in range(8): lampje(5, k % 2 == 0); time.sleep(.4)
    t('HUI: Record knippert, dus nog niet rood', len(post) == n, post[n:])
    lampje(4, True); lampje(5, True); time.sleep(1.6); t('HUI: Record brandt, dus rood', len(post) == n + 1 and post[-1][1]['recording'] is True and post[-1][1]['source'] == 'midi', post[n:])
    lampje(5, False); lampje(4, False); lampje(3, True); time.sleep(.6); t('HUI: gestopt, dus uit', post[-1][1]['recording'] is False and len(post) == n + 2, post[n:])
    t('en op de poort van Mackie wordt een ping niet beantwoord', (uit.send(mido.Message('note_on', note=0, velocity=0)), antwoord(terug, .5))[1] is None)
except (ImportError, OSError) as e: t('MIDI getest', False, repr(e))
# het adres wijzigen in de plugin, terwijl de app draait: een naam en een andere poort
srv2 = HTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv2.serve_forever, daemon=True).start()
srv.shutdown(); srv.server_close(); inst.write_text(json.dumps({'home_assistant': 'localhost', 'poort': srv2.server_port, 'webhook': 'ander', 'ip': '', 'ip_van': ''})); loop(4)
b = json.loads(inst.read_text()); t('app volgt het nieuwe adres en onthoudt het IP-adres', b['ip'] == '127.0.0.1' and b['ip_van'] == 'localhost' and b['webhook'] == 'ander', b)
n = len(post); song.record_mode = True; loop(1.0); t('opname gaat naar het nieuwe adres', len(post) == n + 1 and post[-1][0] == '/api/webhook/ander' and post[-1][1]['recording'] is True, post[n:]); song.record_mode = False; loop(1.0)
song.record_mode = True; loop(1.0); n = len(post); app.terminate(); app.wait(10); loop(5); t('app gestopt tijdens de opname: het script neemt over', post[-1][1] == {'recording': True, 'opname': True, 'source': 'arrangement', 'from': 'live'}, post[n:])
live.disconnect(); time.sleep(.3); t('Live dicht: uit', post[-1][1]['recording'] is False)
# wie versie 1.0 al had, moet niets opnieuw instellen
subprocess.run(['defaults', 'delete', 'me.natrix.reclicht'], capture_output=True); subprocess.run(['defaults', 'write', 'me.natrix.reclicht', 'eersteKeer', '-bool', 'true']); app = subprocess.Popen([BIN], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(4)
t('na een update van versie 1.0: lampen blijven gekozen, start nog altijd mee op', app.poll() is None and voorkeur('lampen') == '1' and voorkeur('startMee') == '1', [voorkeur(k) for k in ('lampen', 'startMee', 'versie')]); app.terminate(); app.wait(10)
print('ALLES GOED' if all(ok) else 'ER ZIJN FOUTEN'); sys.exit(0 if all(ok) else 1)
