# Philips Hue zonder Home Assistant, op een echte Mac: de gebouwde app, een nagebootste Live en een nagebootste Hue Bridge.
# Gebruik: sudo -H python3 hulp/proef_hue.py <app>. Als beheerder, want anders vraagt macOS op een scherm of de app je netwerk op mag, en op een bouwserver klikt niemand op Sta toe.
import hashlib, json, os, pathlib, subprocess, sys, time, types
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import nep_hue
APP = os.path.abspath(sys.argv[1]); BIN = APP + '/Contents/MacOS/Rec-licht'; map_ = pathlib.Path.home() / 'Library/Application Support/Rec-licht'; ok = []
inst, kop, blad = (map_ / n for n in ('instellingen.json', 'hue.json', 'hue-stand.json')); map_.mkdir(parents=True, exist_ok=True)
def t(n, v, x=''): ok.append(bool(v)); print('goed ' if v else 'FOUT ', n, '' if v else str(x)[:300], flush=True)
def wacht(f, s=12):
    e = time.time() + s
    while time.time() < e:
        if f(): return True
        time.sleep(.1)
    return bool(f())
def start(): return subprocess.Popen([BIN], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
def dicht(a): a.terminate(); a.wait(12)
def koppeling(): return json.loads(kop.read_text())
# het echte script uit de app, met een nagebootste Live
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
def loop(d):
    e = time.time() + d
    while time.time() < e: live.update_display(); time.sleep(.03)
def neem_op(aan, d=1.5): song.record_mode = aan; loop(d)

subprocess.run(['defaults', 'delete', 'me.natrix.reclicht'], capture_output=True); [f.unlink(missing_ok=True) for f in (kop, blad)]; inst.write_text(json.dumps({'wegen': ['hue']}))
brug = nep_hue.Brug(adres='0.0.0.0'); brug.meld(); gekozen = dict(lampen=[{'id': nep_hue.id(n), 'naam': 'x', 'kamer': '', 'kleur': True} for n in (1, 2, 3, 5)], klaar=True, sterkte=80)
p = subprocess.Popen(['dns-sd', '-B', '_hue._tcp', 'local'], stdout=subprocess.PIPE, text=True); time.sleep(3); p.terminate(); zoekt = ' -1 local.' not in p.communicate()[0]
if zoekt:
    app = start(); t('de Hue Bridge vanzelf gevonden op het netwerk', wacht(lambda: any(p == '/api' for _, p, _ in brug.log), 15), brug.log)
    time.sleep(2); t('zonder druk op de knop komt de app er niet in', not kop.exists() and not any(brug.sleutels), brug.log)
    brug.druk(); t('na een druk op de knop is ze gekoppeld', wacht(kop.exists), brug.log[-4:]); time.sleep(1.5); k = koppeling()
    t('de sleutel staat in een bestand dat enkel jij kan lezen', kop.stat().st_mode & 0o777 == 0o600 and k['id'] == brug.nummer and len(k['vinger']) == 64 and k['adres'].endswith(':%d' % brug.poort), k)
    n = len(brug.log); time.sleep(3); t('gekoppeld: de app klopt niet meer aan', not any(p == '/api' for _, p, _ in brug.log[n:]), brug.log[n:]); dicht(app)
else:
    print('info  op deze bouwmachine mag niets zich melden op het netwerk (zo zijn de Intel-Macs van GitHub), dus koppelen we met de hand')
    o = lambda *a, i=None: subprocess.run(['openssl', *a], input=i, capture_output=True, check=True).stdout
    k = dict(adres='127.0.0.1:%d' % brug.poort, id=brug.nummer, sleutel=brug.sleutel, vinger=hashlib.sha256(o('pkey', '-pubin', '-outform', 'DER', i=o('x509', '-in', brug.cert, '-noout', '-pubkey'))[-65:]).hexdigest())
k.update(gekozen); kop.write_text(json.dumps(k)); kop.chmod(0o600)
voor = brug.foto(); vier = {'Links', 'Rechts', 'Deur', 'REC-bord'}; terug = lambda: brug.foto() == voor; verschil = lambda: {l['metadata']['name']: {k: l[k] for k in l if l[k] != voor[i][k]} for i, l in brug.lampen.items() if l != voor[i]}
app = start(); time.sleep(3); live = RecLicht.create_instance(song); loop(2.5); brug.log.clear()
song.record_mode = True; begin = time.time()
while not brug.rood() and time.time() < begin + 4: live.update_display(); time.sleep(.005)
snel = time.time() - begin; loop(1.5); print('info  de eerste lamp was rood na %.2f seconden, en er gingen %d vragen naar de bridge' % (snel, len(brug.log)))
t('opname in Live: de gekozen lampen zijn rood, de andere niet', brug.rood() == vier and brug.lampen[nep_hue.id(1)]['dimming']['brightness'] == 80, brug.rood())
t('de namen komen van de bridge', {l['naam'] for l in koppeling()['lampen']} == vier, koppeling()['lampen'])
neem_op(False); t('opname gestopt: alles zoals het stond', terug() and not blad.exists(), verschil())
for _ in range(3): neem_op(True, .4); neem_op(False, .3)
loop(1.5); t('drie korte opnames na elkaar: alles zoals het stond', terug(), verschil())
neem_op(True); l = brug.lampen[nep_hue.id(2)]; l['color']['xy'] = {'x': .2, 'y': .2}; loop(17); t('een lamp die iemand omzet tijdens de opname, wordt weer rood', brug.rood() == vier, brug.rood()); neem_op(False); t('en gaat daarna terug zoals ze voor de opname stond', terug(), verschil())
neem_op(True); app.kill(); app.wait(10); loop(1); vast = brug.rood() == vier; neem_op(False, 4); app = start(); t('app hard gestopt tijdens een opname: na een nieuwe start gaan de lampen terug', vast and wacht(terug, 8), verschil())
loop(3); neem_op(True); rood = brug.rood() == vier; dicht(app); t('app gewoon gestopt tijdens een opname: de lampen gaan eerst nog terug', rood and terug(), verschil()); neem_op(False)
app = start(); time.sleep(3); brug.stop(); vals = nep_hue.Brug('001788fffe999999', poort=brug.poort, adres='0.0.0.0') # een ander toestel op het oude adres
if zoekt: # en de bridge zit ergens anders
    brug = nep_hue.Brug(vorige=brug, adres='0.0.0.0'); brug.meld(); loop(3); song.record_mode = True; e = time.time() + 25
    while time.time() < e and brug.rood() != vier: loop(.2)
    t('de bridge kreeg een ander adres: teruggevonden, en de lampen worden rood', brug.rood() == vier and koppeling()['adres'].endswith(':%d' % brug.poort), koppeling()['adres'])
else: loop(3); neem_op(True, 6)
t('het toestel op het oude adres kreeg de sleutel nooit te zien', not any(vals.sleutels), vals.log); neem_op(False, 2); vals.stop()
if not zoekt: brug = nep_hue.Brug(vorige=brug, poort=brug.poort, adres='0.0.0.0'); loop(8)
t('en ook daar gaan ze terug', terug(), verschil())
neem_op(True); brug.stop(); neem_op(False, 3); brug = nep_hue.Brug(vorige=brug, poort=brug.poort, adres='0.0.0.0'); brug.meld(); t('de bridge viel weg tijdens de opname: zodra ze er weer is, gaan de lampen terug', len(brug.rood()) == 4 and wacht(terug, 35), verschil())
brug.sleutel = 'een nieuwe sleutel'; loop(1); neem_op(True, 2); t('uit de bridge gewist: er wordt niets rood, en de app blijft staan', not brug.rood() and app.poll() is None, brug.rood()); neem_op(False)
live.disconnect(); dicht(app); brug.stop()
print('ALLES GOED' if all(ok) else 'ER ZIJN FOUTEN'); sys.exit(0 if all(ok) else 1)
