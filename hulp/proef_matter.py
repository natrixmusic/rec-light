# Matter op een echte Mac: de gebouwde app koppelt met de muis aan een nagebootste Matter-bridge en een losse lamp, en zet ze daarna rood tijdens een opname.
# Eerst: npm ci in hulp/matter. Gebruik: sudo -H python3 hulp/proef_matter.py <app> <map voor de foto's> <muis> [tijd]
# Als beheerder, want anders vraagt macOS op een scherm of de app je netwerk op mag, en op een bouwserver klikt niemand op Sta toe.
import json, os, pathlib, subprocess, sys, tempfile, threading, time, types
sys.dont_write_bytecode = True; hier = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, hier); import proef_venster
APP, FOTO, MUIS = (os.path.abspath(a) for a in sys.argv[1:4]); BIN = APP + '/Contents/MacOS/Rec-licht'; map_ = pathlib.Path.home() / 'Library/Application Support/Rec-licht'; map_.mkdir(parents=True, exist_ok=True); ok = []
WEG = '12491107533' # een geldige code waar geen enkel toestel op wacht
def t(n, v, x=''): ok.append(bool(v)); print('goed ' if v else 'FOUT ', n, '' if v else str(x)[:600], flush=True)
def wacht(f, s=12):
    e = time.time() + s
    while time.time() < e:
        if f(): return True
        time.sleep(.05)
    return bool(f())
class Toestel:
    def __init__(b, los=False): b.los, b.map = los, tempfile.mkdtemp(); b.begin(False)
    def begin(b, houd=True):
        b.stand, b.code, b.netten, b.klaar, b.rest = {}, '', None, False, []
        b.p = subprocess.Popen(['node', 'nep_matter.mjs'], cwd=hier + '/matter', stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=dict(os.environ, LAMP_MAP=b.map, LAMP_HOUD='01'[houd], LAMP_LOS='01'[b.los]))
        threading.Thread(target=b.lees, daemon=True).start(); wacht(lambda: b.klaar or b.p.poll() is not None, 30)
    def lees(b):
        for r in b.p.stdout:
            w, _, d = r.strip().partition(' ')
            if w == 'STAND': d = json.loads(d); b.stand[d['naam']] = d
            elif w == 'CODE': b.code = d
            elif w == 'NETTEN': b.netten = int(d)
            elif w == 'KLAAR': b.klaar = True
            else: b.rest.append(r.rstrip())
    def rood(b): return {n for n, s in b.stand.items() if s['aan'] and ('modus' not in s or s['modus'] == 1 and abs(s['x'] - 45318) < 600)}
    def zie(b): return {n: (s['aan'], s.get('sterkte'), s.get('modus'), s.get('wit') if s.get('modus') == 2 else (s.get('x'), s.get('y'))) for n, s in b.stand.items()}
    def stop(b): b.p.stdin.close(); b.p.wait(20)
def start(): return subprocess.Popen([BIN], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
def dicht(a): a.terminate(); a.wait(12)
class CS(object):
    def __init__(s, c): s.c = c
    def song(s): return s.c
    def log_message(s, *m): pass
    def show_message(s, m): pass
    def update_display(s): pass
    def disconnect(s): pass
fw, cs = types.ModuleType('_Framework'), types.ModuleType('_Framework.ControlSurface'); cs.ControlSurface = CS; sys.modules.update({'_Framework': fw, '_Framework.ControlSurface': cs}); sys.path.insert(0, APP + '/Contents/Resources')
import RecLicht
song = types.SimpleNamespace(record_mode=False, is_playing=True, is_counting_in=False, tracks=[])
def loop(d, tot=lambda: False):
    b = time.time()
    while time.time() < b + d and not tot(): live.update_display(); time.sleep(.01)
    return time.time() - b
def neem_op(aan, d=1.5): song.record_mode = aan; loop(d)

subprocess.run(['defaults', 'delete', 'me.natrix.reclicht'], capture_output=True); [f.unlink() for f in map_.glob('*.json')]
subprocess.run(['screencapture', '-x', tempfile.mkdtemp() + '/x.png'], timeout=30); time.sleep(3) # de eerste schermfoto brengt een vraag van macOS naar voren, en die neemt het toetsenbord mee
brug, lamp = Toestel(), Toestel(True); t('de nagebootste bridge en lamp staan klaar', brug.klaar and lamp.klaar and len(brug.code) == len(lamp.code) == 11 and len(brug.stand) == 4, brug.rest[-5:] + lamp.rest[-5:])
voor, voor1 = brug.zie(), lamp.zie(); drie = {'Links', 'Rechts', 'REC-bord'}; terug = lambda: brug.zie() == voor; terug1 = lambda: lamp.zie() == voor1; alles = lambda: brug.rood() == drie and lamp.rood() == {'Proeflamp'}
rood = {'ROOD': lambda: ' '.join(sorted(brug.rood() | lamp.rood()))}; codes = {'REC_CODE': brug.code, 'REC_CODE2': lamp.code, 'REC_CODE_WEG': WEG}
if 'tijd' in sys.argv[4:]: t('een code die nergens bij hoort', proef_venster.draai(APP, FOTO, MUIS, 'mattertijd', codes))
t('koppelen met de muis', proef_venster.draai(APP, FOTO, MUIS, 'matter', codes, rood)); t('na de proef in het venster staat alles zoals het stond', wacht(lambda: terug() and terug1(), 3), [brug.zie(), lamp.zie()]); t('elk toestel kent nu één bediener', brug.netten == lamp.netten == 1, [brug.netten, lamp.netten])
log = lambda w: subprocess.run(['log', 'show', '--last', '12m', '--info', '--debug', '--style', 'compact', '--predicate', 'process == "Rec-licht" AND eventMessage CONTAINS "%s"' % w], capture_output=True, text=True).stdout.count(w)
keer = log('over DNS-SD'), log('over BLE'); t('Matter zoekt enkel op het netwerk, nooit met Bluetooth: daar hebben we de toelating niet voor', keer[0] > 0 and keer[1] == 0, keer)
geheim = [map_ / 'matter.json', map_ / 'matter-net.json']; t('de sleutels staan in bestanden die enkel jij kan lezen', all(f.exists() and f.stat().st_mode & 0o777 == 0o600 for f in geheim), list(map_.glob('*')))
def verbruik(): u, m = subprocess.run(['ps', '-o', 'time=,rss=', '-p', str(app.pid)], capture_output=True, text=True).stdout.split(); m2, s2 = u.split(':')[-2:]; return int(m2) * 60 + float(s2), int(m) // 1024
app = start(); time.sleep(4); live = RecLicht.create_instance(song); loop(2.5); v = verbruik(); loop(15); v2 = verbruik(); print('info  in rust: %.1f%% van een processor, %d MB geheugen' % ((v2[0] - v[0]) / .15, v2[1])); song.record_mode = True
print('info  de eerste lamp was rood na %.2f seconden, alles na %.2f' % (loop(8, lambda: brug.rood() | lamp.rood()), loop(8, alles))); loop(1)
t('opname in Live: de gekozen lampen zijn rood, de andere niet', alles() and not brug.stand['Gang']['aan'], [brug.zie(), lamp.zie()]); neem_op(False); t('opname gestopt: alles zoals het stond', terug() and terug1(), [brug.zie(), lamp.zie()])
for _ in range(3): neem_op(True, .4); neem_op(False, .3)
loop(1.5); t('drie korte opnames na elkaar: alles zoals het stond', terug() and terug1(), [brug.zie(), lamp.zie()])
neem_op(True); app.kill(); app.wait(10); loop(1); vast = alles(); neem_op(False, 4); app = start(); t('app hard gestopt tijdens een opname: na een nieuwe start gaan de lampen terug', vast and wacht(lambda: terug() and terug1(), 12), [brug.zie(), lamp.zie()])
loop(4); neem_op(True, 2); vast = alles(); dicht(app); t('app gewoon gestopt tijdens een opname: de lampen gaan eerst nog terug', vast and terug() and terug1(), [brug.zie(), lamp.zie()]); neem_op(False)
app = start(); time.sleep(4); loop(2.5); neem_op(True, 2); vast = brug.rood() == drie; brug.stop(); neem_op(False, 3); t('de bridge viel weg tijdens de opname: de losse lamp gaat gewoon terug', vast and terug1(), lamp.zie()); brug.begin(); vast = brug.rood() == drie; b = time.time()
t('en zodra de bridge er weer is, gaan haar lampen terug', vast and wacht(terug, 100), [brug.zie(), brug.rest[-5:]]); print('info  dat duurde %.0f seconden' % (time.time() - b)); loop(2)
lamp.stop(); time.sleep(1); song.record_mode = True; d = loop(8, lambda: brug.rood() == drie); song.record_mode = False; d2 = loop(8, terug); t('een lamp zonder stroom houdt de andere niet op', d < 2 and d2 < 2, [d, d2, brug.zie()]); print('info  rood na %.2f seconden, terug na %.2f' % (d, d2))
live.disconnect(); dicht(app)
t('lamp verwijderen en ontkoppelen met de muis', proef_venster.draai(APP, FOTO, MUIS, 'matterweg', codes, rood)); t('en de bridge is ons ook vergeten', wacht(lambda: not brug.netten, 15), brug.netten); t('haar lampen staan zoals ze stonden', terug(), brug.zie()); brug.stop()
print('ALLES GOED' if all(ok) else 'ER ZIJN FOUTEN'); sys.exit(0 if all(ok) else 1)
